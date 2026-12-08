/**
 * AgentService starter-agents spec (2026-12-09, "No AI agent replies").
 *
 * Regression: `GET /ai/agents` returned `[]` forever — no agent was
 * ever seeded and the app's create-agent dialog is a stub, so a user
 * could never reach an agent. The service now auto-provisions starter
 * agents on a user's first list. These tests assert:
 *   - a fresh user's list is honestly non-empty (the starters),
 *   - every starter model is served by Groq on this deployment
 *     (OpenRouter is dead, Gemini generation is 402 — neither may
 *     appear as a starter model),
 *   - seeding is once per owner (a deleted starter stays deleted),
 *   - a seeded agent genuinely runs through the gateway (stubbed
 *     gateway; the assertion is that the runtime calls it with the
 *     starter's Groq model id and returns the reply).
 */
import { AgentService, STARTER_AGENTS, GROQ_SERVED_MODEL_IDS } from './agent.service';
import { AgentRuntimeService } from './agent-runtime.service';
import { GROQ_MODELS } from '../providers/groq.adapter';

describe('AgentService starter agents', () => {
  it('seeds starter agents on a fresh user\'s first list', async () => {
    const svc = new AgentService();
    const agents = await svc.listAgents('owner1');
    expect(agents).toHaveLength(STARTER_AGENTS.length);
    expect(STARTER_AGENTS.length).toBeGreaterThanOrEqual(2);
    // Same set the service advertises, one agent per starter, owner-scoped.
    expect(agents.map((a) => a.name).sort()).toEqual(STARTER_AGENTS.map((s) => s.name).sort());
    expect(agents.every((a) => a.ownerId === 'owner1')).toBe(true);
    expect(agents.every((a) => a.enabled)).toBe(true);
    expect(new Set(agents.map((a) => a.id)).size).toBe(agents.length);
    expect(new Set(agents.map((a) => a.modelId)).size).toBe(agents.length);
  });

  it('every starter model is served by Groq on this deployment', () => {
    const groqIds = new Set(GROQ_MODELS.map((m) => m.id));
    expect(GROQ_SERVED_MODEL_IDS.length).toBe(GROQ_MODELS.length);
    for (const starter of STARTER_AGENTS) {
      expect(groqIds.has(starter.modelId)).toBe(true);
      expect(GROQ_SERVED_MODEL_IDS).toContain(starter.modelId);
    }
    // The dead providers must never appear as a starter model.
    expect(STARTER_AGENTS.map((s) => s.modelId)).not.toContain('deepseek-v4.1-flash');
    expect(STARTER_AGENTS.map((s) => s.modelId)).not.toContain('gemma3:12b');
    expect(STARTER_AGENTS.map((s) => s.modelId)).not.toContain('gemini-2.5-flash');
    expect(STARTER_AGENTS.map((s) => s.modelId)).not.toContain('openrouter/free');
  });

  it('seeding is idempotent and once per owner: a deleted starter stays deleted', async () => {
    const svc = new AgentService();
    const first = await svc.listAgents('owner1');
    const second = await svc.listAgents('owner1');
    expect(second.map((a) => a.id).sort()).toEqual(first.map((a) => a.id).sort());

    // Another owner gets their own starters, not owner1's.
    const other = await svc.listAgents('owner2');
    expect(other).toHaveLength(STARTER_AGENTS.length);
    expect(other.every((a) => a.ownerId === 'owner2')).toBe(true);
    expect(new Set([...first, ...other].map((a) => a.id)).size).toBe(first.length + other.length);

    // Delete every starter: the next list does NOT resurrect them.
    for (const agent of first) await svc.deleteAgent(agent.id, 'owner1');
    expect(await svc.listAgents('owner1')).toHaveLength(0);
  });

  it('does not seed for a user who already has an agent', async () => {
    const svc = new AgentService();
    await svc.createAgent({
      ownerId: 'owner1',
      name: 'mine',
      displayName: 'Mine',
      description: 'My own agent',
      systemInstructions: 'Be helpful.',
      modelId: 'openai/gpt-oss-20b',
    });
    const listed = await svc.listAgents('owner1');
    expect(listed).toHaveLength(1);
    expect(listed[0].name).toBe('mine');
  });

  it('a seeded agent runs end-to-end through the gateway with its Groq model', async () => {
    const svc = new AgentService();
    const agents = await svc.listAgents('owner1');
    const arabic = agents.find((a) => a.name === 'arabic-assistant')!;
    expect(arabic.modelId).toBe('qwen/qwen3.8-27b');

    const seenModels: string[] = [];
    const stubGateway = {
      chat: async (req: { model: string }) => {
        seenModels.push(req.model);
        return { content: 'مرحبا! كيف أساعدك؟' };
      },
    };
    const runtime = new AgentRuntimeService(stubGateway as never);
    const result = await runtime.runAgent({
      agent: arabic,
      ownerId: 'owner1',
      conversationId: 'dm:owner1',
      userMessage: 'مرحبا',
    });
    expect(result.status).toBe('completed');
    expect(result.steps[0]?.content).toBe('مرحبا! كيف أساعدك؟');
    // The run really went through the gateway with the starter's
    // Groq-served model — not a faked reply, not a dead model.
    expect(seenModels).toEqual(['qwen/qwen3.8-27b']);
    expect(new Set(GROQ_MODELS.map((m) => m.id)).has(seenModels[0])).toBe(true);
  });
});
