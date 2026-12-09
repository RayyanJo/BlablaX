import { BadRequestException, ForbiddenException, HttpException, NotFoundException } from '@nestjs/common';
import { MemoryService } from './memory.service';
import { InMemoryMemoryStore, hashGuestToken, memorySearchTokens } from './memory.store';
import { normalizeArabicText } from '../messages/arabic-normalize';

/** Assert a promise rejects with an HttpException of the given status. */
async function expectHttpStatus(promise: Promise<unknown>, status: number): Promise<void> {
  try {
    await promise;
    fail(`expected rejection with HTTP ${status}`);
  } catch (err) {
    expect(err).toBeInstanceOf(HttpException);
    expect((err as HttpException).getStatus()).toBe(status);
  }
}

const CHAT_TXT = `[12/09/2026, 10:00] Ahmad: The meeting is on Monday at 10
[12/09/2026, 10:05] Sara: I will bring the report on Monday
[12/09/2026, 10:06] Ahmad: We agreed to launch on Friday
`;

/** Live-conversation rows shared by the messages mock and the store stand-in. */
const CONV_ROWS = [
  { id: 'm1', conversationId: 'c1', senderId: 'u1', type: 'text', content: 'The meeting is on Monday at 10', createdAt: new Date('2026-09-12T10:00:00Z'), readBy: [] },
  { id: 'm2', conversationId: 'c1', senderId: 'u2', type: 'text', content: 'I will bring the report on Monday', createdAt: new Date('2026-09-12T10:05:00Z'), readBy: [] },
  { id: 'm3', conversationId: 'c1', senderId: 'u1', type: 'text', content: 'We agreed to launch on Friday', createdAt: new Date('2026-09-12T10:06:00Z'), readBy: [] },
  { id: 'm4', conversationId: 'c1', senderId: 'u1', type: 'text', content: 'قررنا الاجتماع يوم الخميس الساعة خمسة المسا', createdAt: new Date('2026-09-12T10:07:00Z'), readBy: [] },
];

/**
 * In-memory store plus a token-based live-conversation search, so the
 * service's ask-over-conversation path is exercised through the same
 * store method production uses (PgMemoryStore.searchConversationMessages),
 * not through the keyword-based MessagesService.search.
 */
class TestMemoryStore extends InMemoryMemoryStore {
  async searchConversationMessages(conversationId: string, question: string, limit: number) {
    const tokens = memorySearchTokens(question);
    return CONV_ROWS.filter(
      (m) => m.conversationId === conversationId && tokens.some((t) => normalizeArabicText(m.content).includes(t)),
    )
      .slice(0, limit)
      .map((m) => ({ id: m.id, senderId: m.senderId, content: m.content, createdAt: m.createdAt }));
  }
}

function makeConvs() {
  const members: Record<string, string[]> = { c1: ['u1', 'u2'], c2: ['u1'] };
  return {
    get: async (id: string, viewerId?: string) => {
      if (!members[id]) throw new NotFoundException('Conversation not found');
      if (viewerId !== undefined && !members[id].includes(viewerId)) throw new ForbiddenException('Not a participant');
      return { id, type: 'group', title: 'Test', participants: members[id].map((userId) => ({ userId, role: 'member' as const, joinedAt: new Date() })), createdBy: 'u1', createdAt: new Date() };
    },
  } as never;
}

function makeMessages() {
  const rows = CONV_ROWS;
  return {
    search: async (_userId: string, query: string, limit: number) => {
      // Token-based stand-in for the real ranked search (same
      // stop-word filtering as the import search).
      const tokens = memorySearchTokens(query);
      return rows
        .filter((m) => tokens.some((t) => m.content.toLowerCase().includes(t)))
        .slice(0, limit);
    },
    list: async (conversationId: string, limit: number) =>
      rows.filter((m) => m.conversationId === conversationId).slice(0, limit),
  } as never;
}

function makeGateway() {
  const calls: Array<{ system: string }> = [];
  const gateway = {
    calls,
    chatFreeTier: async (req: { messages: Array<{ role: string; content: string }> }) => {
      const system = req.messages.find((m) => m.role === 'system')?.content ?? '';
      calls.push({ system });
      if (system.includes('Extract decisions')) {
        return { content: '[{"text": "Launch on Friday", "kind": "decision", "messageRef": 3}, {"text": "Meeting on Monday at 10", "kind": "appointment", "dueAt": "2026-09-14T10:00:00Z", "messageRef": 1}]' };
      }
      return { content: 'The meeting is on Monday at 10 [1].' };
    },
  };
  return gateway;
}

const users = {
  findById: async (id: string) => ({ id, displayName: id === 'u1' ? 'Ahmad' : id === 'u2' ? 'Sara' : 'Stranger' }),
} as never;

function makeService() {
  const store = new TestMemoryStore();
  const gateway = makeGateway();
  const svc = new MemoryService(store, makeConvs(), makeMessages(), gateway as never, users);
  return { svc, store, gateway };
}

describe('MemoryService — WhatsApp import', () => {
  it('imports a chat, lists it owner-only, and deletes it in one call', async () => {
    const { svc } = makeService();
    const res = await svc.importWhatsApp('u1', { buffer: Buffer.from(CHAT_TXT, 'utf8'), originalname: 'family_chat.txt' }, true);
    expect(res.messageCount).toBe(3);
    expect(res.participants).toEqual(['Ahmad', 'Sara']);
    expect(res.importId).toBeTruthy();

    expect(await svc.listImports('u1')).toHaveLength(1);
    expect(await svc.listImports('u2')).toHaveLength(0); // owner-private

    // Another user cannot delete (or even learn it exists).
    await expect(svc.deleteImport('u2', res.importId)).rejects.toThrow(NotFoundException);
    expect(await svc.deleteImport('u1', res.importId)).toEqual({ deleted: true });
    expect(await svc.listImports('u1')).toHaveLength(0);
    await expect(svc.ask('u1', { importId: res.importId, question: 'when is the meeting?' })).rejects.toThrow(NotFoundException);
  });

  it('refuses without confirmRights and refuses an unparseable file', async () => {
    const { svc } = makeService();
    await expect(
      svc.importWhatsApp('u1', { buffer: Buffer.from(CHAT_TXT, 'utf8'), originalname: 'x.txt' }, false),
    ).rejects.toThrow(BadRequestException);
    await expect(
      svc.importWhatsApp('u1', { buffer: Buffer.from('hello\nno dates here\n', 'utf8'), originalname: 'x.txt' }, true),
    ).rejects.toThrow(BadRequestException);
  });
});

describe('MemoryService — ask', () => {
  it('answers from an import with real message citations', async () => {
    const { svc, store, gateway } = makeService();
    const imp = await svc.importWhatsApp('u1', { buffer: Buffer.from(CHAT_TXT, 'utf8'), originalname: 'x.txt' }, true);
    const res = await svc.ask('u1', { importId: imp.importId, question: 'When is the meeting?' });
    expect(res.source).toBe('import');
    expect(res.answer).toMatch(/Monday/);
    expect(gateway.calls).toHaveLength(1);
    expect(res.citations.length).toBeGreaterThan(0);
    const storedIds = (await store.listImportMessages(imp.importId, 10)).map((m) => m.id);
    expect(storedIds).toContain(res.citations[0].messageId);
    expect(res.citations[0].senderName).toBe('Ahmad');
    expect(res.citations[0].snippet).toMatch(/Monday/);
  });

  it('answers a natural Arabic question from an import with real citations', async () => {
    const { svc, gateway } = makeService();
    const AR_TXT = `[09/12/2026, 19:00] أحمد: قررنا نروح على المطعم يوم الجمعة الساعة سبعة
[09/12/2026, 19:05] سارة: تمام، بجيب السيارة
`;
    const imp = await svc.importWhatsApp('u1', { buffer: Buffer.from(AR_TXT, 'utf8'), originalname: 'x.txt' }, true);
    // The live probe: "شو قررنا؟" — "شو" drops, "قررنا" is the token.
    const res = await svc.ask('u1', { importId: imp.importId, question: 'شو قررنا؟' });
    expect(res.source).toBe('import');
    expect(gateway.calls).toHaveLength(1);
    expect(res.citations.length).toBeGreaterThan(0);
    expect(res.citations[0].senderName).toBe('أحمد');
    expect(res.citations[0].snippet).toMatch(/المطعم/);
  });

  it('says plainly when there is no evidence — no gateway call, no quota spent', async () => {
    const { svc, gateway, store } = makeService();
    const imp = await svc.importWhatsApp('u1', { buffer: Buffer.from(CHAT_TXT, 'utf8'), originalname: 'x.txt' }, true);
    const res = await svc.ask('u1', { importId: imp.importId, question: 'What is the price of bitcoin?' });
    expect(res.answer).toMatch(/could not find/i);
    expect(res.citations).toEqual([]);
    expect(gateway.calls).toHaveLength(0);
    expect(await store.countAiCallsToday('u1')).toBe(0);
  });

  it('requires exactly one of importId / conversationId', async () => {
    const { svc } = makeService();
    await expect(svc.ask('u1', { question: 'hi' })).rejects.toThrow(BadRequestException);
    await expect(svc.ask('u1', { importId: 'x', conversationId: 'c1', question: 'hi' })).rejects.toThrow(BadRequestException);
  });

  it('live ask: non-member 403, opt-in off 403, opt-in on works with an AI-read notice', async () => {
    const { svc } = makeService();
    await expect(svc.ask('u3', { conversationId: 'c1', question: 'when is the meeting?' })).rejects.toThrow(ForbiddenException);
    await expect(svc.ask('u1', { conversationId: 'c1', question: 'when is the meeting?' })).rejects.toThrow(ForbiddenException);
    expect(await svc.setOptIn('u1', 'c1', true)).toEqual({ enabled: true });
    const res = await svc.ask('u1', { conversationId: 'c1', question: 'when is the meeting?' });
    expect(res.source).toBe('conversation');
    expect(res.answer).toMatch(/Monday/);
    expect(res.aiReadNotice).toMatch(/read by AI/i);
    expect(res.citations[0].messageId).toBe('m1');
  });

  it('live ask: natural Arabic question finds the decision via the store search', async () => {
    const { svc, gateway } = makeService();
    await svc.setOptIn('u1', 'c1', true);
    // The live probe: "متى الاجتماع؟" — "متى" is a stop-word, "الاجتماع" is the token.
    const res = await svc.ask('u1', { conversationId: 'c1', question: 'متى الاجتماع؟' });
    expect(res.source).toBe('conversation');
    expect(gateway.calls).toHaveLength(1);
    expect(res.citations.length).toBeGreaterThan(0);
    expect(res.citations[0].messageId).toBe('m4');
    expect(res.citations[0].senderName).toBe('Ahmad');
    expect(res.citations[0].snippet).toMatch(/الخميس/);
  });

  it('enforces the strict shared daily cap (successes only)', async () => {
    process.env.MEMORY_DAILY_AI_LIMIT = '2';
    try {
      const { svc } = makeService();
      const imp = await svc.importWhatsApp('u1', { buffer: Buffer.from(CHAT_TXT, 'utf8'), originalname: 'x.txt' }, true);
      await svc.ask('u1', { importId: imp.importId, question: 'when is the meeting?' });
      await svc.ask('u1', { importId: imp.importId, question: 'when is the meeting?' });
      await expectHttpStatus(svc.ask('u1', { importId: imp.importId, question: 'when is the meeting?' }), 429);
    } finally {
      delete process.env.MEMORY_DAILY_AI_LIMIT;
    }
  });
});

describe('MemoryService — decisions board', () => {
  it('manual CRUD is members-only', async () => {
    const { svc } = makeService();
    await expect(svc.listDecisions('u3', 'c1')).rejects.toThrow(ForbiddenException);
    await expect(svc.createDecision('u1', 'c1', { text: '  ', kind: 'decision' })).rejects.toThrow(BadRequestException);
    await expect(svc.createDecision('u1', 'c1', { text: 'x', kind: 'foo' as never })).rejects.toThrow(BadRequestException);
    const d = await svc.createDecision('u1', 'c1', { text: 'Launch Friday', kind: 'decision' });
    expect(await svc.listDecisions('u2', 'c1')).toHaveLength(1);
    const updated = await svc.updateDecision('u2', d.id, { kind: 'appointment', dueAt: '2026-09-18T09:00:00Z' });
    expect(updated.kind).toBe('appointment');
    expect(updated.dueAt).toEqual(new Date('2026-09-18T09:00:00Z'));
    await expect(svc.updateDecision('u3', d.id, { text: 'hijack' })).rejects.toThrow(ForbiddenException);
    expect(await svc.deleteDecision('u1', d.id)).toEqual({ deleted: true });
    expect(await svc.listDecisions('u1', 'c1')).toHaveLength(0);
  });

  it('extraction needs opt-in, stores cited decisions, and dedupes on re-run', async () => {
    const { svc } = makeService();
    await expect(svc.extractDecisions('u1', 'c1')).rejects.toThrow(ForbiddenException);
    await svc.setOptIn('u1', 'c1', true);
    const first = await svc.extractDecisions('u1', 'c1');
    expect(first).toHaveLength(2);
    expect(first.find((d) => d.kind === 'appointment')?.dueAt).toEqual(new Date('2026-09-14T10:00:00Z'));
    expect(first.find((d) => d.text === 'Launch on Friday')?.messageId).toBe('m3');
    const second = await svc.extractDecisions('u1', 'c1');
    expect(second).toHaveLength(0); // already on the board
    expect(await svc.listDecisions('u1', 'c1')).toHaveLength(2);
  });
});

describe('MemoryService — guest links', () => {
  it('creates an unguessable token link; the page shows display names only; revoke + expiry + unknown all 404', async () => {
    const { svc, store } = makeService();
    await expect(svc.createGuestLink('u3', 'c1')).rejects.toThrow(ForbiddenException);
    const link = await svc.createGuestLink('u1', 'c1', 7);
    expect(link.token).toMatch(/^[A-Za-z0-9_-]{43}$/); // 32 random bytes, base64url
    expect(link.url).toContain(`/api/v1/guest/${link.token}`);
    expect(link.url).not.toContain(link.id);

    const page = await svc.getGuestPage(link.token, 'ip-1');
    expect(page.title).toBe('Test');
    expect(page.messages).toHaveLength(4); // CONV_ROWS (m1–m4)
    expect(page.messages[0].senderName).toBe('Ahmad');
    expect(JSON.stringify(page)).not.toMatch(/@/); // no emails anywhere

    await expect(svc.getGuestPage('definitely-not-a-token', 'ip-1')).rejects.toThrow(NotFoundException);
    // The stored form is a hash, never the raw token.
    const stored = await store.getGuestLink(link.id);
    expect(stored?.tokenHash).toBe(hashGuestToken(link.token));
    expect(stored?.tokenHash).not.toContain(link.token);

    // Revoked links stop working.
    await svc.revokeGuestLink('u1', link.id);
    await expect(svc.getGuestPage(link.token, 'ip-1')).rejects.toThrow(NotFoundException);

    // Expired links stop working too.
    const expired = await store.createGuestLink({ conversationId: 'c1', tokenHash: hashGuestToken('expired-token'), expiresAt: new Date(Date.now() - 1000), createdBy: 'u1' });
    expect(expired).toBeTruthy();
    await expect(svc.getGuestPage('expired-token', 'ip-1')).rejects.toThrow(NotFoundException);
  });

  it('rate-limits the guest page per IP', async () => {
    const { svc } = makeService();
    for (let i = 0; i < 30; i++) {
      await expect(svc.getGuestPage('bad-token', 'ip-rl')).rejects.toThrow(NotFoundException);
    }
    await expectHttpStatus(svc.getGuestPage('bad-token', 'ip-rl'), 429);
    // A different IP is unaffected.
    await expect(svc.getGuestPage('bad-token', 'ip-other')).rejects.toThrow(NotFoundException);
  });
});
