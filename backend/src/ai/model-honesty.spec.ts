/**
 * Fix round 2, item 5 — model picker honesty.
 *
 * - (a) The free-tier default with no explicit model: qwen for
 *   Arabic-heavy chats, gpt-oss-120b otherwise (controller + gateway
 *   chain agree); the non-Arabic default is unchanged.
 * - (b) Gemini models are enabled:false (402 prepay, never serve) in
 *   GET /ai/models, and no chat can start on them.
 * - (c) Every AI reply path returns the model that ACTUALLY served:
 *   chat/free (failover id, not the requested dead id), stream/free
 *   (final chunk carries `model`), ask-ai (response `model`) and @AI
 *   mention replies (message `model`) — the last two are covered in
 *   mention.service.spec.ts / ask-ai.spec.ts / mention-hook.spec.ts.
 *
 * No live provider call is made: global fetch is mocked.
 */
import { AiGatewayService, FreeTierChainExhaustedError } from './ai-gateway.service';
import { AiController } from './ai.controller';
import { UsageService, InMemoryUsageStore } from './usage.service';
import { GeminiAdapter, GEMINI_MODELS } from './providers/gemini.adapter';
import { defaultFreeTierModel } from './free-tier';

const PROVIDER_ENV_VARS = ['OPENAI_API_KEY', 'ANTHROPIC_API_KEY', 'GEMINI_API_KEY', 'GOOGLE_GEMINI_API_KEY', 'GROQ_API_KEY', 'OPENROUTER_API_KEY', 'OLLAMA_BASE_URL', 'COMPATIBLE_AI_API_KEY', 'COMPATIBLE_AI_BASE_URL'];

function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json' } });
}

function errorResponse(status: number, message: string): Response {
  return new Response(JSON.stringify({ error: { message, code: status } }), { status, headers: { 'Content-Type': 'application/json' } });
}

function sseResponse(sse: string): Response {
  return new Response(sse, { status: 200, headers: { 'Content-Type': 'text/event-stream' } });
}

function chatOk(model: string, content = 'hello') {
  return jsonResponse({
    id: 'gen-1',
    model,
    choices: [{ message: { content }, finish_reason: 'stop' }],
    usage: { prompt_tokens: 5, completion_tokens: 3, total_tokens: 8 },
  });
}

describe('free-tier default model (item 5a)', () => {
  it('defaultFreeTierModel: qwen for Arabic, gpt-oss-120b otherwise', () => {
    expect(defaultFreeTierModel(true)).toBe('qwen/qwen3.8-27b');
    expect(defaultFreeTierModel(false)).toBe('openai/gpt-oss-120b');
  });

  it('gateway chain starts on qwen for Arabic-heavy input, gpt-oss otherwise', async () => {
    const originalFetch = globalThis.fetch;
    const saved = { ...process.env };
    process.env.GROQ_API_KEY = 'groq-test';
    const seenModels: string[] = [];
    globalThis.fetch = jest.fn(async (url: string, init?: RequestInit) => {
      const body = JSON.parse(String(init?.body ?? '{}')) as { model?: string };
      seenModels.push(body.model ?? '');
      return chatOk(body.model ?? 'openai/gpt-oss-120b', 'ok');
    }) as unknown as typeof fetch;
    try {
      const gateway = new AiGatewayService(new UsageService(new InMemoryUsageStore()));
      await gateway.chatFreeTier(
        { model: 'openai/gpt-oss-120b', messages: [{ role: 'user', content: 'مرحبا، كيف حالك اليوم؟' }] },
        { userId: 'u1' },
      );
      expect(seenModels[0]).toBe('qwen/qwen3.8-27b');
      await gateway.chatFreeTier(
        { model: 'openai/gpt-oss-120b', messages: [{ role: 'user', content: 'Hello, how are you today?' }] },
        { userId: 'u2' },
      );
      expect(seenModels[1]).toBe('openai/gpt-oss-120b');
    } finally {
      globalThis.fetch = originalFetch;
      for (const k of PROVIDER_ENV_VARS) {
        if (saved[k] === undefined) delete process.env[k];
        else process.env[k] = saved[k];
      }
    }
  });

  it('controller passes the Arabic default (qwen) when no model is given, gpt-oss otherwise', async () => {
    const gatewayStub = {
      chatFreeTier: jest.fn(async (req: unknown) => ({ model: 'qwen/qwen3.8-27b', provider: 'groq', content: 'ok', toolCalls: [], usage: { promptTokens: 1, completionTokens: 1, totalTokens: 2 }, failoverUsed: false, finishReason: 'stop' as const })),
    };
    const controller = new AiController(gatewayStub as never, new UsageService(new InMemoryUsageStore()), {} as never);
    const req = { user: { id: 'u1', plan: 'free' } } as never;
    const modelOf = (callIndex: number) => (gatewayStub.chatFreeTier.mock.calls[callIndex][0] as { model: string }).model;
    await controller.chatFree({ messages: [{ role: 'user', content: 'مرحبا، ما الوقت؟' }] } as never, req);
    expect(modelOf(0)).toBe('qwen/qwen3.8-27b');
    await controller.chatFree({ messages: [{ role: 'user', content: 'Hello, what time is it?' }] } as never, req);
    expect(modelOf(1)).toBe('openai/gpt-oss-120b');
    // An explicit model still wins.
    await controller.chatFree({ model: 'openai/gpt-oss-20b', messages: [{ role: 'user', content: 'hi' }] } as never, req);
    expect(modelOf(2)).toBe('openai/gpt-oss-20b');
  });
});

describe('Gemini models disabled (item 5b)', () => {
  it('GEMINI_MODELS are enabled:false with the 402 reason in the catalogue', () => {
    expect(GEMINI_MODELS.map((m) => m.id).sort()).toEqual(['gemini-2.5-flash', 'gemini-2.5-pro']);
    expect(GEMINI_MODELS.every((m) => m.enabled === false)).toBe(true);
  });

  it('GET /ai/models still lists them with enabled:false (app filters), and supportsModel refuses them', async () => {
    const saved = { ...process.env };
    process.env.GEMINI_API_KEY = 'gemini-test';
    try {
      const adapter = new GeminiAdapter();
      const models = await adapter.listModels();
      expect(models.filter((m) => m.id.startsWith('gemini-'))).toHaveLength(2);
      expect(models.every((m) => m.enabled === false)).toBe(true);
      expect(await adapter.supportsModel('gemini-2.5-flash')).toBe(false);
      expect(await adapter.supportsModel('gemini-2.5-pro')).toBe(false);
      const gateway = new AiGatewayService(new UsageService(new InMemoryUsageStore()));
      const listed = await gateway.listModels();
      const gemini = listed.filter((m) => m.provider === 'gemini');
      expect(gemini).toHaveLength(2);
      expect(gemini.every((m) => m.enabled === false)).toBe(true);
    } finally {
      for (const k of PROVIDER_ENV_VARS) {
        if (saved[k] === undefined) delete process.env[k];
        else process.env[k] = saved[k];
      }
    }
  });

  it('a direct chat on a Gemini model fails honestly instead of silently serving another model', async () => {
    const saved = { ...process.env };
    process.env.GEMINI_API_KEY = 'gemini-test';
    try {
      const gateway = new AiGatewayService(new UsageService(new InMemoryUsageStore()));
      await expect(
        gateway.chat({ model: 'gemini-2.5-flash', messages: [{ role: 'user', content: 'hi' }] }, { userId: 'u1' }),
      ).rejects.toThrow(/No enabled provider can serve model "gemini-2.5-flash"/);
    } finally {
      for (const k of PROVIDER_ENV_VARS) {
        if (saved[k] === undefined) delete process.env[k];
        else process.env[k] = saved[k];
      }
    }
  });
});

describe('returned model equals the serving model (item 5c)', () => {
  let originalFetch: typeof fetch;
  let saved: Record<string, string | undefined>;

  beforeEach(() => {
    originalFetch = globalThis.fetch;
    saved = {};
    for (const k of PROVIDER_ENV_VARS) saved[k] = process.env[k];
    process.env.GROQ_API_KEY = 'groq-test';
    process.env.GEMINI_API_KEY = 'gemini-test';
    process.env.OPENROUTER_API_KEY = 'openrouter-test';
  });

  afterEach(() => {
    globalThis.fetch = originalFetch;
    for (const k of PROVIDER_ENV_VARS) {
      if (saved[k] === undefined) delete process.env[k];
      else process.env[k] = saved[k];
    }
  });

  const gateway = () => new AiGatewayService(new UsageService(new InMemoryUsageStore()));

  /** Groq 429 -> Gemini 402 -> OpenRouter 200 serving a concrete model. */
  function mockChainFailover(servingModel: string) {
    globalThis.fetch = jest.fn(async (url: string) => {
      if (String(url).includes('api.groq.com')) return errorResponse(429, 'rate limited');
      if (String(url).includes('generativelanguage.googleapis.com')) {
        return errorResponse(402, 'switched to prepay, credit balance required');
      }
      if (String(url).includes('openrouter.ai')) return chatOk(servingModel, 'served by openrouter');
      throw new Error(`unexpected URL ${url}`);
    }) as unknown as typeof fetch;
  }

  it('chat/free requesting a dead model returns the failover model id, not the requested one', async () => {
    mockChainFailover('meta-llama/llama-3.1-8b-instruct:free');
    const res = await gateway().chatFreeTier(
      { model: 'gemini-2.5-flash', messages: [{ role: 'user', content: 'hi' }] },
      { userId: 'u1' },
      { startModel: 'gemini-2.5-flash' },
    );
    expect(res.model).toBe('meta-llama/llama-3.1-8b-instruct:free');
    expect(res.model).not.toBe('gemini-2.5-flash');
    expect(res.failoverUsed).toBe(true);
    expect(res.content).toBe('served by openrouter');
  });

  it('chat/free with no failover returns the model that served', async () => {
    globalThis.fetch = jest.fn(async (url: string, init?: RequestInit) => {
      const body = JSON.parse(String(init?.body ?? '{}')) as { model?: string };
      return chatOk(body.model ?? 'openai/gpt-oss-120b', 'direct');
    }) as unknown as typeof fetch;
    const res = await gateway().chatFreeTier(
      { model: 'openai/gpt-oss-120b', messages: [{ role: 'user', content: 'hi' }] },
      { userId: 'u1' },
    );
    expect(res.model).toBe('openai/gpt-oss-120b');
    expect(res.failoverUsed).toBe(false);
  });

  it('stream/free final chunk carries the serving model (failover id, not the requested one)', async () => {
    globalThis.fetch = jest.fn(async (url: string) => {
      if (String(url).includes('api.groq.com')) return errorResponse(429, 'rate limited');
      if (String(url).includes('generativelanguage.googleapis.com')) return errorResponse(402, 'prepay');
      if (String(url).includes('openrouter.ai')) {
        return sseResponse(
          'data: {"choices":[{"delta":{"content":"hel"},"finish_reason":null}]}\n\n' +
            'data: {"choices":[{"delta":{"content":"lo"},"finish_reason":null}]}\n\n' +
            'data: {"choices":[{"delta":{},"finish_reason":"stop"}]}\n\n',
        );
      }
      throw new Error(`unexpected URL ${url}`);
    }) as unknown as typeof fetch;
    const chunks: Array<{ delta: string; done: boolean; model?: string }> = [];
    for await (const chunk of gateway().streamFreeTier(
      { model: 'gemini-2.5-flash', messages: [{ role: 'user', content: 'hi' }] },
      { userId: 'u1' },
      { startModel: 'gemini-2.5-flash' },
    )) {
      chunks.push(chunk);
    }
    expect(chunks.map((c) => c.delta).join('')).toBe('hello');
    const last = chunks[chunks.length - 1];
    expect(last.done).toBe(true);
    expect(last.model).toBe('openrouter/free');
    expect(last.model).not.toBe('gemini-2.5-flash');
    // Non-final chunks carry no model.
    expect(chunks.slice(0, -1).every((c) => c.model === undefined)).toBe(true);
  });

  it('a chain where every link fails throws the honest chain error (never a generic TypeError)', async () => {
    globalThis.fetch = jest.fn(async (url: string) => {
      if (String(url).includes('api.groq.com')) return errorResponse(429, 'rate limited');
      if (String(url).includes('generativelanguage.googleapis.com')) return errorResponse(402, 'prepay');
      if (String(url).includes('openrouter.ai')) {
        // OpenRouter 200-with-error (item 6): must surface as a
        // ProviderRequestError, so the chain error names it.
        return jsonResponse({ error: { message: 'Provider returned error', code: 502 } });
      }
      throw new Error(`unexpected URL ${url}`);
    }) as unknown as typeof fetch;
    await expect(
      gateway().chatFreeTier({ model: 'openai/gpt-oss-120b', messages: [{ role: 'user', content: 'hi' }] }, { userId: 'u1' }),
    ).rejects.toBeInstanceOf(FreeTierChainExhaustedError);
    await expect(
      gateway().chatFreeTier({ model: 'openai/gpt-oss-120b', messages: [{ role: 'user', content: 'hi' }] }, { userId: 'u1' }),
    ).rejects.toThrow(/Provider returned error/);
    // And it is NOT the old symptom: no status-less TypeError.
    try {
      await gateway().chatFreeTier({ model: 'openai/gpt-oss-120b', messages: [{ role: 'user', content: 'hi' }] }, { userId: 'u1' });
      throw new Error('should have thrown');
    } catch (err) {
      expect(err).not.toBeInstanceOf(TypeError);
      expect(err).toBeInstanceOf(FreeTierChainExhaustedError);
      expect((err as Error).message).not.toMatch(/Cannot read propert/);
    }
  });
});
