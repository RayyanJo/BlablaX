/**
 * Agent Council spec: multi-item agenda, round-robin turns, moderator
 * control, proposal approval queue, no-gateway refusal.
 *
 * The gateway is stubbed: chat() returns a canned reply per model and,
 * on proposal-round calls, a ```proposal JSON block. No live provider
 * is ever called here.
 */
import { CouncilService, COUNCIL_ALLOWED_MODELS, COUNCIL_CHAT_MAX_ATTEMPTS, COUNCIL_CHAT_RETRY_DELAYS_MS, COUNCIL_LAST_TURN_MAX_RESPONSE_TOKENS, COUNCIL_MAX_PROMPT_TOKENS, COUNCIL_MAX_RESPONSE_TOKENS, COUNCIL_TURN_PACING_MS, DEFAULT_COUNCIL_AGENDA, DEFAULT_COUNCIL_ROSTER } from './council.service';
import { GROQ_MODELS } from '../providers/groq.adapter';
import { estimateMessagesTokens, ProviderRequestError } from '../providers/provider.interface';

/** Replace the service's internal sleep with a recorder: delays are captured, never waited. */
function recordDelays(svc: CouncilService): number[] {
  const delays: number[] = [];
  (svc as unknown as { sleep: (ms: number) => Promise<void> }).sleep = async (ms: number) => {
    delays.push(ms);
  };
  return delays;
}

const PROPOSAL_REPLY =
  'Here is my proposal:\n```proposal\n' +
  JSON.stringify({
    title: 'Faster conversation search',
    target: 'backend/src/messages/message-search.controller.ts',
    change: 'Add ranking by recency and match quality.',
    patch: '--- a/message-search.controller.ts\n+++ b/message-search.controller.ts\n@@ -1 +1 @@\n-// TODO\n+// ranked search\n',
    risks: 'Ranking changes may surprise users used to chronological order.',
  }) +
  '\n```';

const SINGLE_ITEM = [
  { title: 'Improve search in conversations', target: 'backend/src/messages/message-search.controller.ts' },
];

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
    recordDelays(svc); // pacing must not slow the suite down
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
    recordDelays(svc); // pacing must not slow the suite down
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

  it('start on a completed room returns the room with its proposals instead of erroring (live room "test", 2026-12-09)', async () => {
    const gateway = stubGateway();
    const chatSpy = jest.spyOn(gateway, 'chat');
    const svc = new CouncilService(gateway as never);
    recordDelays(svc);
    const council = svc.createCouncil(createInput({ maxTurnsPerItem: 1, agenda: SINGLE_ITEM }));
    const done = await svc.start('owner1', council.id);
    expect(done.status).toBe('completed');
    expect(done.proposals).toHaveLength(1);
    const callsBefore = chatSpy.mock.calls.length;
    // A second start must NOT error and must NOT re-run the debate.
    const again = await svc.start('owner1', council.id);
    expect(again.status).toBe('completed');
    expect(again.proposals).toHaveLength(1);
    expect(again.proposals[0].id).toBe(done.proposals[0].id);
    expect(chatSpy.mock.calls.length).toBe(callsBefore);
    // stepTurn and stop on the finished room are idempotent too.
    expect((await svc.stepTurn('owner1', council.id)).status).toBe('completed');
    expect(svc.stop('owner1', council.id).status).toBe('completed');
  });

  it('a room that finished without ever debating is repaired and runs when started again', async () => {
    const svc = new CouncilService(stubGateway() as never);
    recordDelays(svc);
    const council = svc.createCouncil(createInput({ maxTurnsPerItem: 1, agenda: SINGLE_ITEM }));
    // Simulate the stuck live room: status 'completed' with zero
    // agent turns and zero proposals (e.g. start() with every item
    // skipped completes instantly; a timed-out client leaves the app
    // showing the create-time snapshot). Reached through the
    // in-memory store directly — there is no public path that
    // produces this contradictory state on purpose.
    const stored = (svc as unknown as { councils: Map<string, { status: string }> }).councils.get(council.id)!;
    stored.status = 'completed';
    const done = await svc.start('owner1', council.id);
    expect(done.status).toBe('completed');
    expect(done.messages.filter((m) => m.senderType === 'agent')).toHaveLength(1);
    expect(done.proposals).toHaveLength(1);
  });

  it('a room stopped by a transient failure with zero turns can be started again once the failure clears', async () => {
    let fail = true;
    const gateway = {
      chat: async (req: { model: string; messages: Array<{ content: string }> }) => {
        if (fail) throw new Error('GROQ_API_KEY is not configured.');
        return stubGateway().chat(req);
      },
    };
    const svc = new CouncilService(gateway as never);
    recordDelays(svc);
    const council = svc.createCouncil(createInput({ maxTurnsPerItem: 1, agenda: SINGLE_ITEM }));
    await expect(svc.start('owner1', council.id)).rejects.toThrow(/GROQ_API_KEY/);
    expect(svc.getCouncil('owner1', council.id).status).toBe('stopped');
    expect(svc.getCouncil('owner1', council.id).messages).toHaveLength(0);
    fail = false;
    const done = await svc.start('owner1', council.id);
    expect(done.status).toBe('completed');
    expect(done.proposals).toHaveLength(1);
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
    recordDelays(svc); // pacing must not slow the suite down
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
    // its own slightly larger cap for the JSON block). Ordinary turns
    // keep 512; only the LAST turn — which must end with the proposal
    // block — gets the larger cap (truncation fix, 2026-12-09).
    const turnRequests = requests.filter((r) => !r.messages.some((m) => m.content.includes('Write your proposal')));
    expect(turnRequests.length).toBe(6);
    for (const req of turnRequests.slice(0, -1)) {
      expect(req.maxTokens).toBe(COUNCIL_MAX_RESPONSE_TOKENS);
    }
    expect(turnRequests[turnRequests.length - 1].maxTokens).toBe(COUNCIL_LAST_TURN_MAX_RESPONSE_TOKENS);
    // Later turns carry the rolling summary instead of the full old
    // transcript: turn 4+ must mention the earlier debate compactly
    // and must NOT contain the full text of turn 1's long reply.
    const late = requests[3];
    const lateText = late.messages.map((m) => m.content).join('\n');
    expect(lateText).toMatch(/Earlier in this debate/);
    expect(lateText).not.toContain(longReply);
  });

  /* ------------------- resilience: retry + pacing ------------------- */
  // Live failure (2026-12-09): item 1 completed 6 real turns, then
  // the council died at item 2 turn 1 with lastError "fetch failed"
  // and no proposals — Groq's free TPM limit (~8000/min/model) trips
  // on consecutive large-prompt calls, and runTurn never retried.
  // These tests pin the fix: exponential-backoff retry on retryable
  // errors only, pacing between turns, same retry for the proposal
  // round, and an error that names the attempts + last cause.

  it('retries a transient "fetch failed" twice, then completes the turn', async () => {
    let calls = 0;
    const gateway = {
      chat: async (req: { model: string; messages: Array<{ content: string }> }) => {
        calls += 1;
        if (calls <= 2) throw new Error('fetch failed');
        const last = req.messages[req.messages.length - 1]?.content ?? '';
        if (last.includes('Write your proposal')) return { content: PROPOSAL_REPLY };
        return { content: `Reply from ${req.model}: I agree with conditions.` };
      },
    };
    const svc = new CouncilService(gateway as never);
    const delays = recordDelays(svc);
    const council = svc.createCouncil(createInput({ agenda: SINGLE_ITEM, maxTurnsPerItem: 1 }));
    const done = await svc.start('owner1', council.id);
    expect(done.status).toBe('completed');
    expect(done.messages.filter((m) => m.senderType === 'agent')).toHaveLength(1);
    expect(done.proposals).toHaveLength(1);
    // 3 turn attempts (2 failed + 1 ok) + 1 proposal-round call.
    expect(calls).toBe(4);
    // Backoff between the failed attempts: 5s then 15s.
    expect(delays).toContain(COUNCIL_CHAT_RETRY_DELAYS_MS[0]);
    expect(delays).toContain(COUNCIL_CHAT_RETRY_DELAYS_MS[1]);
  });

  it('stops the council naming attempts and cause when the gateway always 429s', async () => {
    let calls = 0;
    const gateway = {
      chat: async () => {
        calls += 1;
        throw new ProviderRequestError('Groq rate limit exceeded (429)', 429);
      },
    };
    const svc = new CouncilService(gateway as never);
    const delays = recordDelays(svc);
    const council = svc.createCouncil(createInput({ agenda: SINGLE_ITEM, maxTurnsPerItem: 1 }));
    await expect(svc.start('owner1', council.id)).rejects.toThrow(/4 attempt/);
    const after = svc.getCouncil('owner1', council.id);
    expect(after.status).toBe('stopped');
    expect(after.lastError).toMatch(/4 attempt/);
    expect(after.lastError).toMatch(/429/);
    expect(after.lastError).toMatch(/qwen\/qwen3\.8-27b/);
    expect(after.messages).toHaveLength(0);
    expect(calls).toBe(COUNCIL_CHAT_MAX_ATTEMPTS);
    // 3 retries with 5s / 15s / 30s backoff.
    expect(delays).toEqual([...COUNCIL_CHAT_RETRY_DELAYS_MS]);
  });

  it('does not retry a non-retryable error: a bad key fails fast after 1 attempt', async () => {
    let calls = 0;
    const gateway = {
      chat: async () => {
        calls += 1;
        throw new Error('GROQ_API_KEY is not configured.');
      },
    };
    const svc = new CouncilService(gateway as never);
    const delays = recordDelays(svc);
    const council = svc.createCouncil(createInput({ agenda: SINGLE_ITEM, maxTurnsPerItem: 1 }));
    await expect(svc.start('owner1', council.id)).rejects.toThrow(/GROQ_API_KEY/);
    expect(calls).toBe(1);
    expect(delays).toHaveLength(0);
    const after = svc.getCouncil('owner1', council.id);
    expect(after.status).toBe('stopped');
    expect(after.lastError).toMatch(/1 attempt/);
    expect(after.lastError).toMatch(/GROQ_API_KEY/);
  });

  it('paces between consecutive turns instead of firing them back-to-back', async () => {
    const svc = new CouncilService(stubGateway() as never);
    const delays = recordDelays(svc);
    const council = svc.createCouncil(createInput({ agenda: SINGLE_ITEM, maxTurnsPerItem: 3 }));
    const done = await svc.start('owner1', council.id);
    expect(done.status).toBe('completed');
    expect(done.messages.filter((m) => m.senderType === 'agent')).toHaveLength(3);
    // Nothing failed, so every recorded delay is a pacing gap:
    // after turn 1, after turn 2, and once before the proposal round.
    expect(delays.length).toBeGreaterThanOrEqual(2);
    expect(delays.every((d) => d === COUNCIL_TURN_PACING_MS)).toBe(true);
  });

  it('retries the proposal round too instead of silently leaving the item proposal-less', async () => {
    let calls = 0;
    const gateway = {
      chat: async (req: { model: string; messages: Array<{ content: string }> }) => {
        calls += 1;
        const last = req.messages[req.messages.length - 1]?.content ?? '';
        if (last.includes('Write your proposal')) {
          // Turn call is #1; proposal attempts #2 and #3 fail, #4 succeeds.
          if (calls <= 3) throw new Error('fetch failed');
          return { content: PROPOSAL_REPLY };
        }
        return { content: 'Plain debate reply, no proposal block.' };
      },
    };
    const svc = new CouncilService(gateway as never);
    const delays = recordDelays(svc);
    const council = svc.createCouncil(createInput({ agenda: SINGLE_ITEM, maxTurnsPerItem: 1 }));
    const done = await svc.start('owner1', council.id);
    expect(done.status).toBe('completed');
    expect(done.proposals).toHaveLength(1);
    expect(calls).toBe(4);
    expect(delays).toContain(COUNCIL_CHAT_RETRY_DELAYS_MS[0]);
    expect(delays).toContain(COUNCIL_CHAT_RETRY_DELAYS_MS[1]);
  });

  /* ------------- proposal capture: array fields + last-turn cap ------------- */
  // Live failure (2026-12-09): the full debate ran (3 items x 6 turns,
  // status completed) but proposals were [] even though two turns
  // volunteered ```proposal blocks. Turn 3 wrote change/risks as JSON
  // arrays (valid JSON, known target) and parseProposalBlock rejected
  // them for not being strings; turn 6's block was cut off mid-string
  // by the 512-token completion cap. These tests pin both fixes.

  it('accepts a proposal block whose change/risks are string arrays and records it', async () => {
    // The live turn-3 block, verbatim in shape: valid JSON, known
    // target, change/risks as arrays.
    const arrayBlock =
      'Some debate prose.\n```proposal\n' +
      JSON.stringify({
        title: 'Arabic-aware search + full-text index',
        target: 'backend/src/messages/message-search.controller.ts',
        change: [
          'Add normalizeArabic helper',
          'Replace LIKE with PostgreSQL full-text query',
          'Add GIN index migration for tsvector',
        ],
        patch: '--- a/message-search.controller.ts\n+++ b/message-search.controller.ts\n',
        risks: ['Migration downtime for large tables', 'Legacy queries may need fallback'],
      }) +
      '\n```';
    const svc = new CouncilService();
    const parsed = svc.parseProposalBlock(arrayBlock);
    expect(parsed).not.toBeNull();
    expect(parsed!.title).toBe('Arabic-aware search + full-text index');
    expect(parsed!.change).toContain('Add normalizeArabic helper');
    expect(parsed!.change).toContain('Replace LIKE with PostgreSQL full-text query');
    expect(parsed!.risks).toContain('Migration downtime for large tables');

    // End to end: the array-form block volunteered in a debate turn
    // is recorded as the item's proposal (no proposal round needed).
    const gateway = { chat: async () => ({ content: arrayBlock }) };
    const svc2 = new CouncilService(gateway as never);
    recordDelays(svc2);
    const council = svc2.createCouncil(createInput({ agenda: SINGLE_ITEM, maxTurnsPerItem: 1 }));
    const done = await svc2.start('owner1', council.id);
    expect(done.status).toBe('completed');
    expect(done.proposals).toHaveLength(1);
    expect(done.proposals[0].target).toBe('backend/src/messages/message-search.controller.ts');
    expect(done.proposals[0].change).toContain('Add normalizeArabic helper');
    expect(done.proposals[0].risks).toContain('Migration downtime');
  });

  it('accepts a proposal block whose patch is a string array', () => {
    const svc = new CouncilService();
    const parsed = svc.parseProposalBlock(
      '```proposal\n' +
        JSON.stringify({
          title: 'Rank search results',
          target: 'backend/src/messages/messages.service.ts',
          change: 'Rank by recency + match quality.',
          patch: ['--- a/messages.service.ts', '+++ b/messages.service.ts', '@@ -1 +1 @@', '-old', '+new'],
          risks: 'Low.',
        }) +
        '\n```',
    );
    expect(parsed).not.toBeNull();
    expect(parsed!.patch).toContain('--- a/messages.service.ts');
    expect(parsed!.patch).toContain('+new');
  });

  /* ------- fence info string + patch as objects (live, 2026-12-09) ------- */
  // Live council council_mxfuf1wm_41_zef1 ran 3 items x 6 turns,
  // status completed, but proposals were [] even though 4 turns
  // volunteered ```proposal blocks:
  //  - 3 blocks opened with "```proposal JSON block" (or with
  //    "(title, target, change, patch, risks)" after it): the models
  //    echo the system prompt's wording as the fence info string,
  //    and the old regex required a newline right after
  //    "```proposal", so the whole block was missed;
  //  - 1 block was an empty fence, closed immediately: nothing to
  //    save, it must still be rejected;
  //  - 1 block had patch as an array of {file, changes} objects,
  //    which the string-array-only parser rejected.
  // These tests pin the tolerant fence + object-array normalisation.

  it('accepts a proposal fence with "JSON block" after ```proposal and records it', async () => {
    const infoBlock =
      'Some debate prose.\n```proposal JSON block\n' +
      JSON.stringify({
        title: 'Faster conversation search',
        target: 'backend/src/messages/message-search.controller.ts',
        change: 'Add ranking by recency and match quality.',
        patch: '--- a/message-search.controller.ts\n+++ b/message-search.controller.ts\n',
        risks: 'Ranking changes may surprise users used to chronological order.',
      }) +
      '\n```';
    const svc = new CouncilService();
    const parsed = svc.parseProposalBlock(infoBlock);
    expect(parsed).not.toBeNull();
    expect(parsed!.title).toBe('Faster conversation search');
    expect(parsed!.target).toBe('backend/src/messages/message-search.controller.ts');

    // End to end: volunteered in a debate turn, it is recorded as
    // the item's proposal (no proposal round needed).
    const gateway = { chat: async () => ({ content: infoBlock }) };
    const svc2 = new CouncilService(gateway as never);
    recordDelays(svc2);
    const council = svc2.createCouncil(createInput({ agenda: SINGLE_ITEM, maxTurnsPerItem: 1 }));
    const done = await svc2.start('owner1', council.id);
    expect(done.status).toBe('completed');
    expect(done.proposals).toHaveLength(1);
    expect(done.proposals[0].title).toBe('Faster conversation search');
  });

  it('accepts a proposal fence with "(title, target, change, patch, risks)" after ```proposal', () => {
    const svc = new CouncilService();
    const parsed = svc.parseProposalBlock(
      '```proposal (title, target, change, patch, risks)\n' +
        JSON.stringify({
          title: 'Rank search results',
          target: 'backend/src/messages/messages.service.ts',
          change: 'Rank by recency + match quality.',
          patch: '--- a/messages.service.ts\n+++ b/messages.service.ts\n',
          risks: 'Low.',
        }) +
        '\n```',
    );
    expect(parsed).not.toBeNull();
    expect(parsed!.title).toBe('Rank search results');
    expect(parsed!.change).toContain('Rank by recency');
  });

  it('still rejects an empty proposal fence with no JSON', () => {
    const svc = new CouncilService();
    // Live: a turn closed the fence immediately after the info string.
    expect(svc.parseProposalBlock('```proposal JSON block (title, target, change, patch, risks)```')).toBeNull();
    // Empty block with a newline but nothing inside.
    expect(svc.parseProposalBlock('```proposal JSON block\n```')).toBeNull();
    expect(svc.parseProposalBlock('```proposal\n```')).toBeNull();
    // Whitespace only inside the fence.
    expect(svc.parseProposalBlock('```proposal JSON block\n   \n```')).toBeNull();
  });

  it('accepts a proposal block whose patch is an array of {file, changes} objects', () => {
    const svc = new CouncilService();
    const parsed = svc.parseProposalBlock(
      '```proposal\n' +
        JSON.stringify({
          title: 'Voice note transcripts',
          target: 'backend/src/messages/message-search.controller.ts',
          change: 'Show transcripts under voice notes.',
          patch: [
            { file: 'lib/models/voice_note.dart', changes: ['Add transcript field', 'Expose duration'] },
            { file: 'lib/screens/chat_screen.dart', changes: 'Show transcript button' },
            { note: 'no file here, stringified as-is' },
          ],
          risks: 'Low.',
        }) +
        '\n```',
    );
    expect(parsed).not.toBeNull();
    expect(parsed!.patch).toContain('lib/models/voice_note.dart');
    expect(parsed!.patch).toContain('Add transcript field');
    expect(parsed!.patch).toContain('Expose duration');
    expect(parsed!.patch).toContain('lib/screens/chat_screen.dart');
    expect(parsed!.patch).toContain('Show transcript button');
    // An object without file+changes falls back to its JSON form.
    expect(parsed!.patch).toContain('"note":"no file here, stringified as-is"');
    // ...but a non-string, non-object element still rejects the block.
    const bad = svc.parseProposalBlock(
      '```proposal\n' +
        JSON.stringify({
          title: 'T',
          target: 'backend/src/messages/messages.service.ts',
          change: 'x',
          patch: [{ file: 'a.ts', changes: ['ok'] }, 42],
          risks: '',
        }) +
        '\n```',
    );
    expect(bad).toBeNull();
  });

  it('still rejects broken JSON, unknown targets, and non-string array items', () => {
    const svc = new CouncilService();
    const block = (obj: Record<string, unknown>) =>
      '```proposal\n' + JSON.stringify(obj) + '\n```';
    // Truncated mid-string, as live (item 2, turn 6): no closing fence.
    expect(
      svc.parseProposalBlock('```proposal\n{"title": "T", "change": "Implement Directionalit'),
    ).toBeNull();
    // Invalid JSON inside a closed fence.
    expect(svc.parseProposalBlock('```proposal\n{"title": "T",\n```')).toBeNull();
    // Unknown target — even with otherwise valid fields.
    expect(
      svc.parseProposalBlock(
        block({ title: 'T', target: 'does/not/exist.ts', change: 'x', patch: '', risks: '' }),
      ),
    ).toBeNull();
    // Array with a non-string element.
    expect(
      svc.parseProposalBlock(
        block({
          title: 'T',
          target: 'backend/src/messages/messages.service.ts',
          change: ['ok', 42],
          patch: '',
          risks: '',
        }),
      ),
    ).toBeNull();
    // Non-string scalar field.
    expect(
      svc.parseProposalBlock(
        block({
          title: 'T',
          target: 'backend/src/messages/messages.service.ts',
          change: 42,
          patch: '',
          risks: '',
        }),
      ),
    ).toBeNull();
    // Missing field.
    expect(
      svc.parseProposalBlock(
        block({
          title: 'T',
          target: 'backend/src/messages/messages.service.ts',
          change: 'x',
          patch: '',
        }),
      ),
    ).toBeNull();
    // No block at all.
    expect(svc.parseProposalBlock('Just prose, no proposal.')).toBeNull();
  });

  it('gives the last turn of each item a larger completion cap so its proposal block is not truncated', async () => {
    const requests: Array<{ model: string; messages: Array<{ content: string }>; maxTokens?: number }> = [];
    const gateway = {
      chat: async (req: { model: string; messages: Array<{ content: string }>; maxTokens?: number }) => {
        requests.push(req);
        const last = req.messages[req.messages.length - 1]?.content ?? '';
        if (last.includes('Write your proposal')) return { content: PROPOSAL_REPLY };
        return { content: 'Plain debate reply, no proposal block.' };
      },
    };
    const svc = new CouncilService(gateway as never);
    recordDelays(svc);
    const council = svc.createCouncil(createInput({ agenda: SINGLE_ITEM, maxTurnsPerItem: 3 }));
    const done = await svc.start('owner1', council.id);
    expect(done.status).toBe('completed');
    const turnRequests = requests.filter((r) => !r.messages.some((m) => m.content.includes('Write your proposal')));
    expect(turnRequests).toHaveLength(3);
    expect(turnRequests[0].maxTokens).toBe(COUNCIL_MAX_RESPONSE_TOKENS);
    expect(turnRequests[1].maxTokens).toBe(COUNCIL_MAX_RESPONSE_TOKENS);
    // Only the last turn gets the larger cap.
    expect(turnRequests[2].maxTokens).toBe(COUNCIL_LAST_TURN_MAX_RESPONSE_TOKENS);
    expect(turnRequests[2].maxTokens).toBeGreaterThan(COUNCIL_MAX_RESPONSE_TOKENS);
    // The last turn is told it is final and must end with the block.
    const lastTurnText = turnRequests[2].messages.map((m) => m.content).join('\n');
    expect(lastTurnText).toMatch(/FINAL turn/);
    expect(lastTurnText).toMatch(/proposal JSON block/);
    // Budget still holds: prompt cap + last-turn cap < Groq 4096/request.
    expect(COUNCIL_MAX_PROMPT_TOKENS + COUNCIL_LAST_TURN_MAX_RESPONSE_TOKENS).toBeLessThan(4096);
  });
});
