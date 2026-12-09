/**
 * Agent Council spec: multi-item agenda, round-robin turns, moderator
 * control, proposal approval queue, no-gateway refusal.
 *
 * The gateway is stubbed: chat() returns a canned reply per model and,
 * on proposal-round calls, a ```proposal JSON block. No live provider
 * is ever called here.
 */
import { CouncilService, COUNCIL_ALLOWED_MODELS, COUNCIL_MAX_PROMPT_TOKENS, COUNCIL_MAX_RESPONSE_TOKENS, DEFAULT_COUNCIL_AGENDA, DEFAULT_COUNCIL_ROSTER } from './council.service';
import { GROQ_MODELS } from '../providers/groq.adapter';
import { estimateMessagesTokens } from '../providers/provider.interface';

function stubGateway() {
  return {
    chat: async (req: { model: string; messages: Array<{ content: string }> }) => {
      const last = req.messages[req.messages.length - 1]?.content ?? '';
      if (last.includes('Write your proposal')) {
        return {
          content:
            'Here is my proposal:\n```proposal\n' +
            JSON.stringify({
              title: 'Faster conversation search',
              target: 'backend/src/messages/message-search.controller.ts',
              change: 'Add ranking by recency and match quality.',
              patch: '--- a/message-search.controller.ts\n+++ b/message-search.controller.ts\n@@ -1 +1 @@\n-// TODO\n+// ranked search\n',
              risks: 'Ranking changes may surprise users used to chronological order.',
            }) +
            '\n```',
        };
      }
      return { content: `Reply from ${req.model}: I agree with conditions.` };
    },
  };
}

function createInput(overrides: Record<string, unknown> = {}) {
  return { ownerId: 'owner1', topic: 'Improve BlablaX chat', ...overrides };
}

describe('CouncilService', () => {
  it('creates a council with the default 3-item agenda in order', () => {
    const svc = new CouncilService();
    const council = svc.createCouncil(createInput());
    expect(council.participants).toHaveLength(3);
    expect(new Set(council.participants.map((p) => p.modelId)).size).toBe(3);
    expect(council.agenda).toHaveLength(3);
    expect(council.agenda.map((a) => a.title)).toEqual(DEFAULT_COUNCIL_AGENDA.map((a) => a.title));
    expect(council.agenda.map((a) => a.order)).toEqual([0, 1, 2]);
    expect(council.agenda.every((a) => a.status === 'pending')).toBe(true);
    expect(council.maxTurnsPerItem).toBe(6);
    expect(council.status).toBe('created');
  });

  it('default roster is Groq-only: every seat is served by a configured provider on this deployment', () => {
    const groqIds = new Set(GROQ_MODELS.map((m) => m.id));
    // Exactly the 3 Groq models — no 4th working Groq model exists,
    // so a 4-seat roster would have to fake a seat or use a dead one.
    expect(DEFAULT_COUNCIL_ROSTER).toHaveLength(3);
    expect(DEFAULT_COUNCIL_ROSTER).toHaveLength(groqIds.size);
    for (const seat of DEFAULT_COUNCIL_ROSTER) {
      expect(seat.provider).toBe('groq');
      expect(groqIds.has(seat.modelId)).toBe(true);
    }
    // No dead seats: the removed OpenRouter (DeepSeek) and Ollama
    // (Gemma) seats must never come back while those providers are
    // unverified on Render.
    expect(DEFAULT_COUNCIL_ROSTER.map((p) => p.modelId)).not.toContain('deepseek-v4.1-flash');
    expect(DEFAULT_COUNCIL_ROSTER.map((p) => p.modelId)).not.toContain('gemma3:12b');
    expect(DEFAULT_COUNCIL_ROSTER.map((p) => p.provider)).not.toContain('openrouter');
    expect(DEFAULT_COUNCIL_ROSTER.map((p) => p.provider)).not.toContain('ollama');
    // The allowed list admits only Groq-served models, so a custom
    // council cannot smuggle a dead seat back in.
    expect([...COUNCIL_ALLOWED_MODELS].sort()).toEqual([...groqIds].sort());
  });

  it('rejects a custom roster with a dead-provider model (OpenRouter DeepSeek / Ollama Gemma)', () => {
    const svc = new CouncilService();
    const groqSeat = { agentId: 'a', displayName: 'A', role: 'arabic', modelId: 'qwen/qwen3.8-27b', provider: 'groq' };
    expect(() =>
      svc.createCouncil(
        createInput({
          participants: [
            groqSeat,
            { agentId: 'b', displayName: 'B', role: 'coding', modelId: 'deepseek-v4.1-flash', provider: 'openrouter' },
          ],
        }),
      ),
    ).toThrow(/not in the council model list/);
    expect(() =>
      svc.createCouncil(
        createInput({
          participants: [
            groqSeat,
            { agentId: 'b', displayName: 'B', role: 'summariser', modelId: 'gemma3:12b', provider: 'ollama' },
          ],
        }),
      ),
    ).toThrow(/not in the council model list/);
  });

  it('rejects bad rosters, unknown models, duplicate models and unknown targets', () => {
    const svc = new CouncilService();
    expect(() =>
      svc.createCouncil(createInput({ participants: [DEFAULT_COUNCIL_AGENDA[0]] } as never)),
    ).toThrow(/2–4/);
    expect(() =>
      svc.createCouncil(
        createInput({
          participants: [
            { agentId: 'a', displayName: 'A', role: 'arabic', modelId: 'nope/not-a-model', provider: 'groq' },
            { agentId: 'b', displayName: 'B', role: 'reasoning', modelId: 'openai/gpt-oss-120b', provider: 'groq' },
          ],
        }),
      ),
    ).toThrow(/not in the council model list/);
    expect(() =>
      svc.createCouncil(
        createInput({
          participants: [
            { agentId: 'a', displayName: 'A', role: 'arabic', modelId: 'openai/gpt-oss-120b', provider: 'groq' },
            { agentId: 'b', displayName: 'B', role: 'reasoning', modelId: 'openai/gpt-oss-120b', provider: 'groq' },
          ],
        }),
      ),
    ).toThrow(/cannot share model/);
    expect(() =>
      svc.createCouncil(createInput({ agenda: [{ title: 'X', target: 'does/not/exist.ts' }] })),
    ).toThrow(/not a known BlablaX/);
    expect(() => svc.createCouncil(createInput({ topic: '   ' }))).toThrow(/topic/);
  });

  it('debates agenda items in sequence with round-robin turns and a per-item cap', async () => {
    const svc = new CouncilService(stubGateway() as never);
    const council = svc.createCouncil(createInput({ maxTurnsPerItem: 2 }));
    const done = await svc.start('owner1', council.id);
    expect(done.status).toBe('completed');
    // 2 turns per item x 3 items = 6 agent messages.
    expect(done.messages.filter((m) => m.senderType === 'agent')).toHaveLength(6);
    // Turns alternate round-robin within each item.
    const item1 = done.messages.filter((m) => m.agendaItemId === done.agenda[0].id);
    expect(item1.map((m) => m.agentId)).toEqual(['agent:arabic', 'agent:reasoning']);
    expect(item1.map((m) => m.turn)).toEqual([1, 2]);
    const item2 = done.messages.filter((m) => m.agendaItemId === done.agenda[1].id);
    expect(item2.map((m) => m.turn)).toEqual([1, 2]);
    expect(item2[0].agentId).toBe('agent:arabic'); // round-robin restarts per item
    // One proposal per agenda item.
    expect(done.proposals).toHaveLength(3);
    expect(done.proposals.map((p) => p.agendaItemId)).toEqual(done.agenda.map((a) => a.id));
    expect(done.agenda.every((a) => a.status === 'completed')).toBe(true);
    expect(done.agenda.every((a) => a.proposalId)).toBe(true);
  });

  it('lets the moderator reorder pending items, skip one, and post messages', async () => {
    const svc = new CouncilService(stubGateway() as never);
    const council = svc.createCouncil(createInput({ maxTurnsPerItem: 1 }));
    const ids = council.agenda.map((a) => a.id);
    // Move the voice-transcription item first.
    const reordered = svc.reorderAgenda('owner1', council.id, [ids[2], ids[0], ids[1]]);
    expect(reordered.agenda.map((a) => a.title)).toEqual([
      'Add voice-message-to-text transcription',
      'Improve search in conversations',
      'Improve the chat conversation UI design',
    ]);
    expect(() => svc.reorderAgenda('owner1', council.id, [ids[0]])).toThrow(/exactly once/);
    expect(() => svc.reorderAgenda('someone-else', council.id, ids)).toThrow(/another user/);
    const skipped = svc.skipAgendaItem('owner1', council.id, ids[1]);
    expect(skipped.agenda.find((a) => a.id === ids[1])!.status).toBe('skipped');
    const withMsg = svc.moderatorMessage('owner1', council.id, 'Focus on Arabic search first.');
    expect(withMsg.messages).toHaveLength(1);
    expect(withMsg.messages[0].senderType).toBe('user');
    expect(withMsg.messages[0].displayName).toMatch(/Moderator/);
    // The skipped item is never debated.
    const done = await svc.start('owner1', council.id);
    expect(done.messages.filter((m) => m.agendaItemId === ids[1])).toHaveLength(0);
    expect(done.proposals).toHaveLength(2);
  });

  it('pauses and resumes, and stop ends the debate', async () => {
    const svc = new CouncilService(stubGateway() as never);
    const council = svc.createCouncil(createInput({ maxTurnsPerItem: 2 }));
    // stepTurn puts the council into running state one turn at a time.
    await svc.stepTurn('owner1', council.id);
    expect(svc.getCouncil('owner1', council.id).messages).toHaveLength(1);
    const paused = svc.pause('owner1', council.id);
    expect(paused.status).toBe('paused');
    await expect(svc.start('owner1', council.id)).rejects.toThrow(/paused/);
    const resumed = svc.resume('owner1', council.id);
    expect(resumed.status).toBe('created');
    const stopped = svc.stop('owner1', council.id);
    expect(stopped.status).toBe('stopped');
    await expect(svc.start('owner1', council.id)).rejects.toThrow(/stopped/);
    expect(() => svc.moderatorMessage('owner1', council.id, 'hi')).toThrow(/stopped/);
  });

  it('refuses to debate with no gateway wired — never a fake reply', async () => {
    const svc = new CouncilService(); // no gateway
    const council = svc.createCouncil(createInput());
    await expect(svc.start('owner1', council.id)).rejects.toThrow(/gateway is not wired/);
    expect(svc.getCouncil('owner1', council.id).status).toBe('created');
    await expect(svc.stepTurn('owner1', council.id)).rejects.toThrow(/gateway is not wired/);
  });

  it('propagates a missing-provider-key error instead of faking a reply', async () => {
    const failing = { chat: async () => { throw new Error('GROQ_API_KEY is not configured.'); } };
    const svc = new CouncilService(failing as never);
    const council = svc.createCouncil(createInput());
    await expect(svc.start('owner1', council.id)).rejects.toThrow(/GROQ_API_KEY/);
    const after = svc.getCouncil('owner1', council.id);
    expect(after.status).toBe('stopped');
    expect(after.lastError).toMatch(/GROQ_API_KEY/);
    expect(after.messages).toHaveLength(0);
  });

  it('proposal queue: approve needs the single-use id, expires, rejects cleanly, never auto-applies', () => {
    const svc = new CouncilService();
    const council = svc.createCouncil(createInput());
    const item = council.agenda[0];
    const proposal = svc.submitProposal('owner1', council.id, {
      agendaItemId: item.id,
      agentId: 'agent:coding',
      title: 'Rank search results',
      target: 'backend/src/messages/message-search.controller.ts',
      change: 'Rank by recency + match quality.',
      patch: '--- a\n+++ b\n',
      risks: 'May surprise users.',
    });
    expect(proposal.status).toBe('pending');
    expect(proposal.approvalId).toBeTruthy();
    // Nothing is applied by submitting: the council object has no
    // "applied" state at all — approval only flips the status flag.
    expect(() => svc.approveProposal('owner1', council.id, proposal.id, 'wrong-id')).toThrow(/does not match/);
    const approved = svc.approveProposal('owner1', council.id, proposal.id, proposal.approvalId);
    expect(approved.status).toBe('approved');
    expect(() => svc.approveProposal('owner1', council.id, proposal.id, proposal.approvalId)).toThrow(/already approved/);
    expect(() => svc.rejectProposal('owner1', council.id, proposal.id)).toThrow(/already approved/);

    // Expired approval: force the window shut, then approve.
    const p2 = svc.submitProposal('owner1', council.id, {
      agendaItemId: item.id,
      title: 'Second',
      target: 'backend/src/messages/messages.service.ts',
      change: 'x',
      patch: '',
      risks: '',
    });
    // Reach into the stored copy via getCouncil view is a copy; expire
    // by submitting then manipulating through a fresh service is not
    // possible, so expire via the live object held in the test through
    // submitProposal's returned reference (same object as the store).
    p2.approvalExpiresAt = new Date(Date.now() - 1000);
    expect(() => svc.approveProposal('owner1', council.id, p2.id, p2.approvalId)).toThrow(/expired/);
    expect(svc.getCouncil('owner1', council.id).proposals.find((p) => p.id === p2.id)!.status).toBe('expired');

    // Reject path.
    const p3 = svc.submitProposal('owner1', council.id, {
      agendaItemId: item.id,
      title: 'Third',
      target: 'backend/src/messages/messages.service.ts',
      change: 'x',
      patch: '',
      risks: '',
    });
    expect(svc.rejectProposal('owner1', council.id, p3.id).status).toBe('rejected');
    expect(() => svc.submitProposal('owner1', council.id, {
      agendaItemId: item.id, title: 'Bad', target: 'nowhere.ts', change: 'x', patch: '', risks: '',
    })).toThrow(/not a known BlablaX/);
  });

  it('agents cannot start a council or DM the user: creation is moderator-only and owner-scoped', () => {
    const svc = new CouncilService();
    const council = svc.createCouncil(createInput());
    expect(() => svc.getCouncil('someone-else', council.id)).toThrow(/another user/);
    expect(() => svc.moderatorMessage('someone-else', council.id, 'hi')).toThrow(/another user/);
    expect(svc.listCouncils('someone-else')).toHaveLength(0);
    expect(svc.listCouncils('owner1')).toHaveLength(1);
    const audit = svc.getAuditLog('owner1', council.id);
    expect(audit.map((e) => e.event)).toContain('council_created');
  });

  it('keeps every turn prompt under the token budget with long replies (4096-token fix)', async () => {
    // The old buildTurnMessages sent the FULL transcript + system
    // prompts every turn: after 2 long gpt-oss turns the prompt blew
    // past Groq's free-plan 4096/request limit and the debate died.
    // Now only the last 2 turns go in full, older turns collapse
    // into a rolling summary, and every call caps its completion.
    const requests: Array<{ model: string; messages: Array<{ role: string; content: string }>; maxTokens?: number }> = [];
    const longReply = 'x'.repeat(30000); // ~7500 tokens per turn
    const gateway = {
      chat: async (req: { model: string; messages: Array<{ role: string; content: string }>; maxTokens?: number }) => {
        requests.push(req);
        return { content: longReply };
      },
    };
    const svc = new CouncilService(gateway as never);
    const council = svc.createCouncil(
      createInput({
        agenda: [{ title: 'Improve search in conversations', target: 'backend/src/messages/message-search.controller.ts' }],
        maxTurnsPerItem: 6,
      }),
    );
    const done = await svc.start('owner1', council.id);
    expect(done.status).toBe('completed');
    expect(done.messages.filter((m) => m.senderType === 'agent')).toHaveLength(6);
    expect(requests.length).toBeGreaterThanOrEqual(6);
    for (const req of requests) {
      expect(estimateMessagesTokens(req.messages as never)).toBeLessThanOrEqual(COUNCIL_MAX_PROMPT_TOKENS);
    }
    // Every debate turn caps its completion (proposal round may use
    // its own slightly larger cap for the JSON block).
    const turnRequests = requests.filter((r) => !r.messages.some((m) => m.content.includes('Write your proposal')));
    expect(turnRequests.length).toBe(6);
    for (const req of turnRequests) {
      expect(req.maxTokens).toBe(COUNCIL_MAX_RESPONSE_TOKENS);
    }
    // Later turns carry the rolling summary instead of the full old
    // transcript: turn 4+ must mention the earlier debate compactly
    // and must NOT contain the full text of turn 1's long reply.
    const late = requests[3];
    const lateText = late.messages.map((m) => m.content).join('\n');
    expect(lateText).toMatch(/Earlier in this debate/);
    expect(lateText).not.toContain(longReply);
  });
});
