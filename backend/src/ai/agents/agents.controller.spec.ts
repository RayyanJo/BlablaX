/**
 * AgentsController HTTP spec (Phase 5–8): agent CRUD + execution.
 *
 * - All routes require JWT auth (401 without a token).
 * - CRUD is owner-scoped: another user gets 404, never the agent.
 * - Disabling an agent makes runs refuse; running in a conversation
 *   outside the allow-list refuses; with no provider key configured a
 *   run in an allowed conversation fails honestly (502-free: the run
 *   result reports `failed` with the real provider reason).
 * - Unknown tools are rejected at creation (400).
 */
import { closeTestApp, createTestApp, http, registerUser, TestApp } from '../../test-utils';

const CREATE_BODY = {
  name: 'helper',
  displayName: 'Helper',
  description: 'Test agent',
  systemInstructions: 'Be helpful.',
  modelId: 'gpt-4o-mini',
  allowedTools: ['send_message'],
  allowedConversationIds: ['conv1'],
};

describe('AgentsController (HTTP)', () => {
  let t: TestApp;
  let owner: { userId: string; token: string };
  let other: { userId: string; token: string };

  beforeEach(async () => {
    t = await createTestApp();
    owner = await registerUser(t, 'agent-owner@blablax.test');
    other = await registerUser(t, 'agent-other@blablax.test');
  });

  afterEach(async () => { await closeTestApp(t); });

  it('requires auth and runs full owner-scoped CRUD', async () => {
    await http(t).get('/api/v1/ai/agents').expect(401);

    // The old bare prefix is gone (Round 1 rename): it must 404, not
    // silently serve the agents API under the wrong path.
    await http(t).get('/api/v1/agents').set('Authorization', `Bearer ${owner.token}`).expect(404);

    const created = await http(t)
      .post('/api/v1/ai/agents')
      .set('Authorization', `Bearer ${owner.token}`)
      .send(CREATE_BODY)
      .expect(201);
    const id = created.body.id as string;
    expect(created.body.ownerId).toBe(owner.userId);
    expect(created.body.enabled).toBe(true);

    const listed = await http(t).get('/api/v1/ai/agents').set('Authorization', `Bearer ${owner.token}`).expect(200);
    expect(listed.body).toHaveLength(1);

    // Another user sees nothing of the owner's agents: 404, not the agent.
    await http(t).get(`/api/v1/ai/agents/${id}`).set('Authorization', `Bearer ${other.token}`).expect(404);
    // ...but their own first list provisions THEIR starter agents
    // (2026-12-09: a fresh user's list is honestly non-empty), never
    // the owner's agent.
    await http(t).get('/api/v1/ai/agents').set('Authorization', `Bearer ${other.token}`).expect(200)
      .then((res) => {
        expect(res.body).toHaveLength(2);
        expect(res.body.every((a: { ownerId: string }) => a.ownerId === other.userId)).toBe(true);
        expect(res.body.map((a: { modelId: string }) => a.modelId).sort()).toEqual([
          'openai/gpt-oss-120b',
          'qwen/qwen3.8-27b',
        ]);
      });

    const fetched = await http(t).get(`/api/v1/ai/agents/${id}`).set('Authorization', `Bearer ${owner.token}`).expect(200);
    expect(fetched.body.displayName).toBe('Helper');

    const updated = await http(t)
      .patch(`/api/v1/ai/agents/${id}`)
      .set('Authorization', `Bearer ${owner.token}`)
      .send({ displayName: 'Helper v2' })
      .expect(200);
    expect(updated.body.displayName).toBe('Helper v2');

    // Run in a disallowed conversation → refused.
    const refused = await http(t)
      .post(`/api/v1/ai/agents/${id}/run`)
      .set('Authorization', `Bearer ${owner.token}`)
      .send({ conversationId: 'conv-other', userMessage: 'hi' })
      .expect(201);
    expect(refused.body.status).toBe('refused');

    // Disable → run refuses even in an allowed conversation.
    await http(t).post(`/api/v1/ai/agents/${id}/disable`).set('Authorization', `Bearer ${owner.token}`).expect(201);
    const refusedDisabled = await http(t)
      .post(`/api/v1/ai/agents/${id}/run`)
      .set('Authorization', `Bearer ${owner.token}`)
      .send({ conversationId: 'conv1', userMessage: 'hi' })
      .expect(201);
    expect(refusedDisabled.body.status).toBe('refused');
    expect(refusedDisabled.body.reason).toMatch(/disabled/);

    // Re-enable → run proceeds to the gateway, which fails honestly
    // with no provider key (status 'failed', real reason, no fake reply).
    await http(t).post(`/api/v1/ai/agents/${id}/enable`).set('Authorization', `Bearer ${owner.token}`).expect(201);
    const failed = await http(t)
      .post(`/api/v1/ai/agents/${id}/run`)
      .set('Authorization', `Bearer ${owner.token}`)
      .send({ conversationId: 'conv1', userMessage: 'hi' })
      .expect(201);
    expect(failed.body.status).toBe('failed');
    expect(failed.body.reason).toMatch(/not configured|missing/i);

    // Audit log has the run entries.
    const audit = await http(t).get(`/api/v1/ai/agents/${id}/audit`).set('Authorization', `Bearer ${owner.token}`).expect(200);
    expect(audit.body.length).toBeGreaterThan(0);

    // Delete → gone.
    await http(t).delete(`/api/v1/ai/agents/${id}`).set('Authorization', `Bearer ${owner.token}`).expect(200);
    await http(t).get(`/api/v1/ai/agents/${id}`).set('Authorization', `Bearer ${owner.token}`).expect(404);
  });

  it('rejects unknown tools at creation', async () => {
    const res = await http(t)
      .post('/api/v1/ai/agents')
      .set('Authorization', `Bearer ${owner.token}`)
      .send({ ...CREATE_BODY, name: 'bad', allowedTools: ['teleport'] })
      .expect(400);
    expect(res.body.message).toMatch(/Unknown tool/);
  });
});
