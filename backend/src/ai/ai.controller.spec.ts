/**
 * AI controller HTTP spec (Phase 5–8): real JWT auth + plan-loaded quota.
 *
 * - A request with no token gets 401 on /ai/models.
 * - A request with a valid JWT issued by AuthService gets 200.
 * - GET /ai/usage returns the caller's real usage summary + plan.
 * - POST /ai/chat with an exhausted plan quota returns 429 with a clear
 *   quota message (never a provider call, never a fake reply).
 * - The same usage under a higher plan is NOT quota-blocked (it proceeds
 *   to the provider and fails with 502 because no provider key is set).
 * - POST /ai/chat/free and /ai/stream/free with a dead free-tier chain
 *   (Gemini 402 → OpenRouter 401) return an honest 502 naming every
 *   failed provider — never silence, never an empty reply/stream.
 */
import { UsageService } from './usage.service';
import type { AiModelInfo } from './providers/provider.interface';
import { closeTestApp, createTestApp, http, registerUser, TestApp } from '../test-utils';

const MODEL: AiModelInfo = {
  id: 'gpt-4o-mini', provider: 'openai', displayName: 'GPT-4o mini', contextWindow: 128_000,
  maxOutputTokens: 4096, supportsStreaming: true, supportsVision: false, supportsTools: true,
  inputPricePer1k: 0.00015, outputPricePer1k: 0.0006, premium: false, enabled: true,
};

describe('AiController (real JWT auth)', () => {
  let t: TestApp;
  let usage: UsageService;

  beforeEach(async () => {
    t = await createTestApp();
    usage = t.app.get(UsageService);
  });

  afterEach(async () => { await closeTestApp(t); });

  it('rejects /ai/models without a token (401)', async () => {
    await http(t).get('/api/v1/ai/models').expect(401);
  });

  it('accepts a valid JWT issued by AuthService on /ai/models (200)', async () => {
    const u = await registerUser(t, 'ai-user@blablax.test');
    const res = await http(t).get('/api/v1/ai/models').set('Authorization', `Bearer ${u.token}`).expect(200);
    expect(Array.isArray(res.body.models)).toBe(true);
  });

  it('GET /ai/usage returns the caller plan + real recorded usage', async () => {
    const u = await registerUser(t, 'usage-user@blablax.test');
    await usage.recordUsage({ userId: u.userId, provider: 'openai', model: MODEL, usage: { promptTokens: 100, completionTokens: 50, totalTokens: 150 } });
    const res = await http(t).get('/api/v1/ai/usage').set('Authorization', `Bearer ${u.token}`).expect(200);
    expect(res.body.userId).toBe(u.userId);
    expect(res.body.plan).toBe('free');
    expect(res.body.totalTokens).toBe(150);
    expect(res.body.requestCount).toBe(1);
  });

  it('POST /ai/chat returns 429 when the free-plan daily quota is exhausted', async () => {
    const u = await registerUser(t, 'quota-user@blablax.test');
    // Free daily limit is 50,000 tokens; record exactly that much usage.
    await usage.recordUsage({ userId: u.userId, provider: 'openai', model: MODEL, usage: { promptTokens: 49_000, completionTokens: 1000, totalTokens: 50_000 } });
    const res = await http(t)
      .post('/api/v1/ai/chat')
      .set('Authorization', `Bearer ${u.token}`)
      .send({ model: 'gpt-4o-mini', messages: [{ role: 'user', content: 'hi' }] })
      .expect(429);
    expect(res.body.message).toMatch(/Daily token quota/);
  });

  it('the same usage under the Plus plan is not quota-blocked (fails at the provider, 502)', async () => {
    const u = await registerUser(t, 'plus-user@blablax.test');
    await t.users.setPlan(u.userId, 'plus');
    await usage.recordUsage({ userId: u.userId, provider: 'openai', model: MODEL, usage: { promptTokens: 49_000, completionTokens: 1000, totalTokens: 50_000 } });
    // Plus daily limit is 500,000 — quota passes; no provider key is set,
    // so the gateway fails honestly with 502 (never a fake reply).
    const res = await http(t)
      .post('/api/v1/ai/chat')
      .set('Authorization', `Bearer ${u.token}`)
      .send({ model: 'gpt-4o-mini', messages: [{ role: 'user', content: 'hi' }] })
      .expect(502);
    expect(res.body.message).toMatch(/provider/i);
  });

  it('POST /ai/chat/free with a dead chain returns 502 naming every failed provider (never silence, never an empty reply)', async () => {
    // Dead chain (2026-12-09): Gemini 402 → OpenRouter 401. The
    // controller must surface the gateway's chain-exhaustion error.
    const savedGemini = process.env.GEMINI_API_KEY;
    const savedOpenRouter = process.env.OPENROUTER_API_KEY;
    const originalFetch = globalThis.fetch;
    process.env.GEMINI_API_KEY = 'test-gemini-key';
    process.env.OPENROUTER_API_KEY = 'test-openrouter-key';
    globalThis.fetch = jest.fn(async (input: any) => {
      const url = String(input);
      if (url.includes('generativelanguage.googleapis.com')) {
        return new Response(JSON.stringify({ error: { message: 'prepay credits depleted' } }), {
          status: 402,
          headers: { 'Content-Type': 'application/json' },
        });
      }
      if (url.includes('openrouter.ai')) {
        return new Response(JSON.stringify({ error: { message: 'User not found' } }), {
          status: 401,
          headers: { 'Content-Type': 'application/json' },
        });
      }
      throw new Error(`unexpected fetch: ${url}`);
    }) as unknown as typeof fetch;
    try {
      const u = await registerUser(t, 'dead-chain-user@blablax.test');
      const res = await http(t)
        .post('/api/v1/ai/chat/free')
        .set('Authorization', `Bearer ${u.token}`)
        .send({ model: 'gemini-2.5-flash', messages: [{ role: 'user', content: 'مرحبا' }] })
        .expect(502);
      expect(res.body.message).toMatch(/All free-tier AI providers failed/);
      expect(res.body.message).toMatch(/gemini/);
      expect(res.body.message).toMatch(/openrouter/);
    } finally {
      globalThis.fetch = originalFetch;
      if (savedGemini === undefined) delete process.env.GEMINI_API_KEY;
      else process.env.GEMINI_API_KEY = savedGemini;
      if (savedOpenRouter === undefined) delete process.env.OPENROUTER_API_KEY;
      else process.env.OPENROUTER_API_KEY = savedOpenRouter;
    }
  });

  it('POST /ai/stream/free with a dead chain emits an SSE error event (never an empty stream)', async () => {
    const savedGemini = process.env.GEMINI_API_KEY;
    const savedOpenRouter = process.env.OPENROUTER_API_KEY;
    const originalFetch = globalThis.fetch;
    process.env.GEMINI_API_KEY = 'test-gemini-key';
    process.env.OPENROUTER_API_KEY = 'test-openrouter-key';
    globalThis.fetch = jest.fn(async (input: any) => {
      const url = String(input);
      if (url.includes('generativelanguage.googleapis.com')) {
        return new Response(JSON.stringify({ error: { message: 'prepay credits depleted' } }), {
          status: 402,
          headers: { 'Content-Type': 'application/json' },
        });
      }
      if (url.includes('openrouter.ai')) {
        return new Response(JSON.stringify({ error: { message: 'User not found' } }), {
          status: 401,
          headers: { 'Content-Type': 'application/json' },
        });
      }
      throw new Error(`unexpected fetch: ${url}`);
    }) as unknown as typeof fetch;
    try {
      const u = await registerUser(t, 'dead-chain-stream-user@blablax.test');
      const res = await http(t)
        .post('/api/v1/ai/stream/free')
        .set('Authorization', `Bearer ${u.token}`)
        .send({ model: 'gemini-2.5-flash', messages: [{ role: 'user', content: 'مرحبا' }] })
        .expect(502);
      expect(res.text).toMatch(/event: error/);
      expect(res.text).toMatch(/All free-tier AI providers failed/);
      expect(res.text).not.toMatch(/data: \[DONE\]/);
    } finally {
      globalThis.fetch = originalFetch;
      if (savedGemini === undefined) delete process.env.GEMINI_API_KEY;
      else process.env.GEMINI_API_KEY = savedGemini;
      if (savedOpenRouter === undefined) delete process.env.OPENROUTER_API_KEY;
      else process.env.OPENROUTER_API_KEY = savedOpenRouter;
    }
  });
});
