/**
 * BlablaX — CompatibleAdapter streaming spec: empty-delta suppression.
 *
 * Regression (2026-12-09): POST /ai/stream/free with openai/gpt-oss-120b
 * streamed endless `{"delta":"","done":false}` frames. gpt-oss is a
 * reasoning model: while it "thinks" every SSE chunk carries only
 * `reasoning_content` (no `content`), and the old streamChat yielded
 * an empty delta for each one. The app ignores empty deltas, so the
 * user saw NOTHING for a long time. The adapter must skip chunks with
 * no visible text, no tool calls and no usage — only the final done
 * chunk may be empty. Reasoning is never surfaced as content.
 *
 * No live provider call is made: global fetch is mocked with canned SSE.
 */
import { CompatibleAdapter } from './compatible.adapter';

function sseResponse(sse: string): Response {
  return new Response(sse, { status: 200, headers: { 'Content-Type': 'text/event-stream' } });
}

describe('CompatibleAdapter.streamChat empty-delta suppression', () => {
  let originalFetch: typeof fetch;
  let savedKey: string | undefined;

  beforeEach(() => {
    originalFetch = globalThis.fetch;
    savedKey = process.env.GROQ_API_KEY;
    process.env.GROQ_API_KEY = 'gsk_test';
  });

  afterEach(() => {
    globalThis.fetch = originalFetch;
    if (savedKey === undefined) delete process.env.GROQ_API_KEY;
    else process.env.GROQ_API_KEY = savedKey;
  });

  const adapter = () =>
    new CompatibleAdapter({
      name: 'groq',
      baseUrl: 'https://api.groq.com/openai/v1',
      apiKeyEnvVar: 'GROQ_API_KEY',
      models: ['openai/gpt-oss-120b'],
    });

  const req = { model: 'openai/gpt-oss-120b', messages: [{ role: 'user' as const, content: 'مرحبا' }] };

  it('yields ZERO non-done frames for a reasoning-only stream', async () => {
    // gpt-oss "thinking": every chunk has reasoning_content only.
    globalThis.fetch = jest.fn(async () =>
      sseResponse(
        'data: {"choices":[{"delta":{"reasoning_content":"Let me think"},"finish_reason":null}]}\n\n' +
          'data: {"choices":[{"delta":{"reasoning_content":"still thinking"},"finish_reason":null}]}\n\n' +
          'data: {"choices":[{"delta":{},"finish_reason":"stop"}]}\n\n',
      ),
    ) as unknown as typeof fetch;

    const chunks: Array<{ delta: string; done: boolean }> = [];
    for await (const chunk of adapter().streamChat(req)) {
      chunks.push(chunk);
      if (chunk.done) break;
    }

    // The old code yielded two empty non-done frames here.
    expect(chunks.filter((c) => !c.done)).toEqual([]);
    expect(chunks[chunks.length - 1]?.done).toBe(true);
  });

  it('skips reasoning chunks but still delivers the real content', async () => {
    globalThis.fetch = jest.fn(async () =>
      sseResponse(
        'data: {"choices":[{"delta":{"reasoning_content":"thinking"},"finish_reason":null}]}\n\n' +
          'data: {"choices":[{"delta":{"content":"مرحبا"},"finish_reason":null}]}\n\n' +
          'data: {"choices":[{"delta":{"content":"!"},"finish_reason":null}]}\n\n' +
          'data: {"choices":[{"delta":{},"finish_reason":"stop"}]}\n\n',
      ),
    ) as unknown as typeof fetch;

    const chunks: Array<{ delta: string; done: boolean }> = [];
    for await (const chunk of adapter().streamChat(req)) {
      chunks.push(chunk);
      if (chunk.done) break;
    }

    const content = chunks.filter((c) => !c.done);
    expect(content.every((c) => c.delta !== '')).toBe(true);
    expect(content.map((c) => c.delta).join('')).toBe('مرحبا!');
    expect(chunks.some((c) => c.done)).toBe(true);
  });

  it('does not skip a tool-call-only chunk (it carries meaning)', async () => {
    globalThis.fetch = jest.fn(async () =>
      sseResponse(
        'data: {"choices":[{"delta":{"tool_calls":[{"index":0,"id":"call_1","function":{"name":"search","arguments":"{}"}}]},"finish_reason":null}]}\n\n' +
          'data: {"choices":[{"delta":{},"finish_reason":"stop"}]}\n\n',
      ),
    ) as unknown as typeof fetch;

    const chunks: Array<{ delta: string; done: boolean; toolCalls?: Array<{ name: string }> }> = [];
    for await (const chunk of adapter().streamChat(req)) {
      chunks.push(chunk);
      if (chunk.done) break;
    }

    const calls = chunks.filter((c) => !c.done);
    expect(calls).toHaveLength(1);
    expect(calls[0]?.toolCalls?.[0]?.name).toBe('search');
  });
});
