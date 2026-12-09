/**
 * Fix round 2, item 6 — OpenRouter 502 investigation (regression).
 *
 * Root cause (verified 2026-12-09): OpenRouter can answer 200 OK with
 * a top-level `error` object instead of `choices` — once the gateway
 * has accepted the request, an upstream failure arrives in the body,
 * not as a status code. The old adapters read `data.choices[0]`
 * unguarded, so that shape threw a status-less TypeError, which the
 * controller could only surface as the generic 502 "AI gateway
 * error" (openrouter/free failed on EVERY call that way). The model
 * id itself is valid (it is in the live /api/v1/models catalogue)
 * and the request shape is a standard OpenAI-compatible call.
 *
 * No live provider call is made: global fetch is mocked.
 */
import { OpenRouterAdapter } from './openrouter.adapter';
import { OpenAiAdapter } from './openai.adapter';
import { CompatibleAdapter } from './compatible.adapter';
import { ProviderRequestError } from './provider.interface';

function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json' } });
}

function sseResponse(sse: string): Response {
  return new Response(sse, { status: 200, headers: { 'Content-Type': 'text/event-stream' } });
}

const REQ = { model: 'openrouter/free', messages: [{ role: 'user' as const, content: 'Say hi' }] };

describe('OpenRouter 200-with-error (fix round 2, item 6)', () => {
  let originalFetch: typeof fetch;
  let savedKey: string | undefined;

  beforeEach(() => {
    originalFetch = globalThis.fetch;
    savedKey = process.env.OPENROUTER_API_KEY;
    process.env.OPENROUTER_API_KEY = 'sk-or-v1-test-key';
  });

  afterEach(() => {
    globalThis.fetch = originalFetch;
    if (savedKey === undefined) delete process.env.OPENROUTER_API_KEY;
    else process.env.OPENROUTER_API_KEY = savedKey;
  });

  const adapter = () => new OpenRouterAdapter();

  it('a 200 with a top-level error throws ProviderRequestError 502 (failover-eligible), never a TypeError', async () => {
    globalThis.fetch = jest.fn(async () =>
      jsonResponse({ error: { message: 'Provider returned error', code: 502 } }),
    ) as unknown as typeof fetch;
    await expect(adapter().chat(REQ)).rejects.toBeInstanceOf(ProviderRequestError);
    await expect(adapter().chat(REQ)).rejects.toMatchObject({ status: 502, retryable: true });
    await expect(adapter().chat(REQ)).rejects.toThrow(/Provider returned error/);
  });

  it('a 200 with no choices at all throws ProviderRequestError 502, never an empty success', async () => {
    globalThis.fetch = jest.fn(async () => jsonResponse({ model: 'openrouter/free' })) as unknown as typeof fetch;
    await expect(adapter().chat(REQ)).rejects.toBeInstanceOf(ProviderRequestError);
    await expect(adapter().chat(REQ)).rejects.toMatchObject({ status: 502 });
  });

  it('a successful call returns the model OpenRouter actually served (auto-router honesty)', async () => {
    globalThis.fetch = jest.fn(async () =>
      jsonResponse({
        id: 'gen-1',
        model: 'meta-llama/llama-3.1-8b-instruct:free',
        choices: [{ message: { content: 'hello' }, finish_reason: 'stop' }],
        usage: { prompt_tokens: 5, completion_tokens: 3, total_tokens: 8 },
      }),
    ) as unknown as typeof fetch;
    const res = await adapter().chat(REQ);
    expect(res.model).toBe('meta-llama/llama-3.1-8b-instruct:free');
    expect(res.content).toBe('hello');
  });

  it('an SSE error frame fails the stream honestly instead of ending with an empty success', async () => {
    globalThis.fetch = jest.fn(async () =>
      sseResponse('data: {"error":{"message":"Upstream provider failed","code":502}}\n\n'),
    ) as unknown as typeof fetch;
    const stream = adapter().streamChat(REQ);
    await expect(stream.next()).rejects.toBeInstanceOf(ProviderRequestError);
    await expect((async () => { try { await adapter().streamChat(REQ).next(); } catch (e) { return e; } })()).resolves.toMatchObject({ status: 502 });
  });
});

describe('OpenAI-compatible adapter 200-with-error (same fix)', () => {
  let originalFetch: typeof fetch;
  let savedKey: string | undefined;

  beforeEach(() => {
    originalFetch = globalThis.fetch;
    savedKey = process.env.OPENAI_API_KEY;
    process.env.OPENAI_API_KEY = 'sk-test-key';
  });

  afterEach(() => {
    globalThis.fetch = originalFetch;
    if (savedKey === undefined) delete process.env.OPENAI_API_KEY;
    else process.env.OPENAI_API_KEY = savedKey;
  });

  it('a 200 with a top-level error throws ProviderRequestError, never a TypeError', async () => {
    globalThis.fetch = jest.fn(async () =>
      jsonResponse({ error: { message: 'upstream blew up', code: 500 } }),
    ) as unknown as typeof fetch;
    const adapter = new OpenAiAdapter();
    await expect(adapter.chat({ model: 'gpt-4o-mini', messages: [{ role: 'user', content: 'hi' }] })).rejects.toBeInstanceOf(ProviderRequestError);
    await expect(adapter.chat({ model: 'gpt-4o-mini', messages: [{ role: 'user', content: 'hi' }] })).rejects.toMatchObject({ status: 500 });
  });

  it('the base CompatibleAdapter has the same guard', async () => {
    globalThis.fetch = jest.fn(async () =>
      jsonResponse({ error: { message: 'boom', code: 503 } }),
    ) as unknown as typeof fetch;
    const adapter = new CompatibleAdapter({ name: 'compatible', baseUrl: 'https://example.invalid/v1', apiKeyEnvVar: 'OPENAI_API_KEY' });
    await expect(adapter.chat({ model: 'x', messages: [{ role: 'user', content: 'hi' }] })).rejects.toMatchObject({ status: 503, retryable: true });
  });
});
