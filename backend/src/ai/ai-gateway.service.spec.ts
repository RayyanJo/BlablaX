/**
 * BlablaX — AI Gateway service spec (full `src/ai/` module).
 *
 * Replaces the deleted thin `src/ai-gateway/` spec: the thin interface
 * module was merged into this module in Phase 2, so its behaviours are
 * asserted here against the real gateway instead.
 *
 * No provider keys are used and no live provider call is made: the env
 * vars are cleared in `beforeEach`, so every adapter reports
 * unconfigured and every chat attempt fails with ProviderKeyMissingError
 * instead of faking a reply.
 */
import { Test } from '@nestjs/testing';
import { AiGatewayService, E2eeAiAccessDeniedError } from './ai-gateway.service';
import { UsageService, InMemoryUsageStore } from './usage.service';
import { ProviderKeyMissingError } from './providers/provider.interface';

const PROVIDER_ENV_VARS = ['OPENAI_API_KEY', 'ANTHROPIC_API_KEY', 'GEMINI_API_KEY', 'GOOGLE_GEMINI_API_KEY', 'GROQ_API_KEY', 'OPENROUTER_API_KEY', 'OLLAMA_BASE_URL', 'COMPATIBLE_AI_API_KEY', 'COMPATIBLE_AI_BASE_URL'];

describe('AiGatewayService (full gateway)', () => {
  let gateway: AiGatewayService;
  let usage: UsageService;
  let savedEnv: Record<string, string | undefined>;

  beforeEach(async () => {
    savedEnv = {};
    for (const key of PROVIDER_ENV_VARS) {
      savedEnv[key] = process.env[key];
      delete process.env[key];
    }
    const m = await Test.createTestingModule({
      providers: [
        AiGatewayService,
        { provide: UsageService, useFactory: () => new UsageService(new InMemoryUsageStore()) },
      ],
    }).compile();
    gateway = m.get(AiGatewayService);
    usage = m.get(UsageService);
  });

  afterEach(() => {
    for (const key of PROVIDER_ENV_VARS) {
      if (savedEnv[key] === undefined) delete process.env[key];
      else process.env[key] = savedEnv[key];
    }
  });

  it('lists no models when no provider is configured (never offers models it cannot run)', async () => {
    const models = await gateway.listModels();
    expect(models).toEqual([]);
  });

  it('lists only the configured provider\'s models once its key is set', async () => {
    process.env.GROQ_API_KEY = 'gsk_test';
    const models = await gateway.listModels();
    const ids = models.map((m) => m.id);
    expect(ids).toEqual(expect.arrayContaining(['openai/gpt-oss-120b', 'openai/gpt-oss-20b', 'qwen/qwen3.8-27b']));
    expect(models.every((m) => m.provider && m.id)).toBe(true);
    // No Anthropic key and no Ollama server are configured, so their
    // models must never appear in the app's picker.
    expect(ids).not.toContain('claude-sonnet-4-5');
    expect(ids).not.toContain('claude-opus-4-1');
    expect(ids).not.toContain('claude-haiku-4-5');
    expect(ids).not.toContain('qwen3:8b');
    expect(ids).not.toContain('gemma3:12b');
    expect(ids).not.toContain('gpt-4o');
  });

  it('refuses E2EE chat without explicit authorisation, before any provider call', async () => {
    await expect(
      gateway.chat(
        { model: 'gpt-4o-mini', messages: [{ role: 'user', content: 'hi' }] },
        { userId: 'u1', isE2eeConversation: true, aiAccessAuthorized: false },
      ),
    ).rejects.toThrow(E2eeAiAccessDeniedError);
  });

  it('refuses to fake a reply when no provider key is configured', async () => {
    await expect(
      gateway.chat(
        { model: 'gpt-4o-mini', messages: [{ role: 'user', content: 'hi' }] },
        { userId: 'u1' },
      ),
    ).rejects.toThrow(ProviderKeyMissingError);
  });

  it('reports every adapter as unconfigured (admin providers view)', async () => {
    const providers = await gateway.providers();
    expect(providers.map((p) => p.name).sort()).toEqual(['anthropic', 'compatible', 'gemini', 'groq', 'ollama', 'openai', 'openrouter']);
    expect(providers.every((p) => p.configured === false)).toBe(true);
    const openai = providers.find((p) => p.name === 'openai');
    expect(openai?.models).toContain('gpt-4o-mini');
    const groq = providers.find((p) => p.name === 'groq');
    expect(groq?.models).toContain('openai/gpt-oss-120b');
  });

  it('reports provider health as not-ok without keys', async () => {
    const health = await gateway.health();
    expect(health).toHaveLength(7);
    expect(health.every((h) => h.ok === false)).toBe(true);
  });
});

describe('AiGatewayService free-tier streaming failover', () => {
  let gateway: AiGatewayService;
  let savedEnv: Record<string, string | undefined>;
  let originalFetch: typeof fetch;

  beforeEach(async () => {
    savedEnv = {};
    for (const key of PROVIDER_ENV_VARS) {
      savedEnv[key] = process.env[key];
      delete process.env[key];
    }
    // Only Gemini + OpenRouter are configured, so the free-tier chain
    // for startModel gemini-2.5-flash is [gemini-flash, openrouter].
    process.env.GEMINI_API_KEY = 'test-gemini-key';
    process.env.OPENROUTER_API_KEY = 'test-openrouter-key';
    originalFetch = globalThis.fetch;
    const m = await Test.createTestingModule({
      providers: [
        AiGatewayService,
        { provide: UsageService, useFactory: () => new UsageService(new InMemoryUsageStore()) },
      ],
    }).compile();
    gateway = m.get(AiGatewayService);
  });

  afterEach(() => {
    globalThis.fetch = originalFetch;
    for (const key of PROVIDER_ENV_VARS) {
      if (savedEnv[key] === undefined) delete process.env[key];
      else process.env[key] = savedEnv[key];
    }
  });

  it('fails over to OpenRouter when Gemini 402s before the first chunk (no empty stream)', async () => {
    // Regression test (2026-12-03): with the Gemini key out of prepay
    // credit, Gemini returns 402 before yielding anything. The old
    // code ended the stream with an empty done chunk instead of trying
    // the next link, so the app showed an empty reply for the default
    // model (gemini-2.5-flash) — "the auto Gemini is not effective".
    const fetchedUrls: string[] = [];
    globalThis.fetch = jest.fn(async (input: any) => {
      const url = String(input);
      fetchedUrls.push(url);
      if (url.includes('generativelanguage.googleapis.com')) {
        return new Response(JSON.stringify({ error: { message: 'prepay credits depleted' } }), {
          status: 402,
          headers: { 'Content-Type': 'application/json' },
        });
      }
      if (url.includes('openrouter.ai')) {
        const sse =
          'data: {"choices":[{"delta":{"content":"أهلاً بك"},"finish_reason":null}]}\n\n' +
          'data: {"choices":[{"delta":{},"finish_reason":"stop"}]}\n\n';
        return new Response(sse, { status: 200, headers: { 'Content-Type': 'text/event-stream' } });
      }
      throw new Error(`unexpected fetch: ${url}`);
    }) as unknown as typeof fetch;

    const chunks: Array<{ delta: string; done?: boolean }> = [];
    for await (const chunk of gateway.streamFreeTier(
      { model: 'gemini-2.5-flash', messages: [{ role: 'user', content: 'مرحبا' }] },
      { userId: 'u1' },
      { startModel: 'gemini-2.5-flash', arabicHeavy: true },
    )) {
      chunks.push(chunk);
      if (chunk.done) break;
    }

    expect(fetchedUrls.some((u) => u.includes('openrouter.ai'))).toBe(true); // failover happened
    expect(chunks.map((c) => c.delta).join('')).toBe('أهلاً بك');
    expect(chunks.some((c) => c.done)).toBe(true);
    expect(chunks).not.toEqual([{ delta: '', done: true }]); // the old empty-stream bug
  });
});

describe('UsageService admin totals (in-memory store)', () => {
  it('starts empty, then sums and lists recorded usage across users', async () => {
    const svc = new UsageService(new InMemoryUsageStore());
    expect((await svc.getTotalUsageThisMonth()).totalTokens).toBe(0);
    expect(await svc.listUsage()).toEqual([]);
    const model = { id: 'gpt-4o-mini', provider: 'openai', displayName: 'GPT-4o mini', contextWindow: 128000, maxOutputTokens: 16384, supportsStreaming: true, supportsVision: true, supportsTools: true, inputPricePer1k: 0.00015, outputPricePer1k: 0.0006, premium: false, enabled: true };
    await svc.recordUsage({ userId: 'u1', provider: 'openai', model, usage: { promptTokens: 10, completionTokens: 5, totalTokens: 15 } });
    await svc.recordUsage({ userId: 'u2', provider: 'openai', model, usage: { promptTokens: 20, completionTokens: 10, totalTokens: 30 } });
    expect((await svc.getTotalUsageThisMonth()).totalTokens).toBe(45);
    expect((await svc.listUsage()).length).toBe(2);
  });
});
