/**
 * BlablaX — OpenAiAdapter streaming spec: empty-delta suppression.
 *
 * Same rule as CompatibleAdapter (see compatible.adapter.spec.ts):
 * reasoning-only chunks (no `content`, no tool calls, no usage) must
 * be skipped so the stream never floods the client with empty
 * non-done frames. Only the final done chunk may be empty.
 * No live provider call is made: global fetch is mocked with canned SSE.
 */
import { OpenAiAdapter } from './openai.adapter';

describe('OpenAiAdapter.streamChat empty-delta suppression', () => {
  let originalFetch: typeof fetch;
  let savedKey: string | undefined;

  beforeEach(() => {
    originalFetch = globalThis.fetch;
    savedKey = process.env.OPENAI_API_KEY;
    process.env.OPENAI_API_KEY = 'sk_test';
  });

  afterEach(() => {
    globalThis.fetch = originalFetch;
    if (savedKey === undefined) delete process.env.OPENAI_API_KEY;
    else process.env.OPENAI_API_KEY = savedKey;
  });

  it('yields ZERO non-done frames for a reasoning-only stream', async () => {
    globalThis.fetch = jest.fn(async () =>
      new Response(
        'data: {"choices":[{"delta":{},"finish_reason":null}]}\n\n' +
          'data: {"choices":[{"delta":{},"finish_reason":null}]}\n\n' +
          'data: {"choices":[{"delta":{},"finish_reason":"stop"}]}\n\n',
        { status: 200, headers: { 'Content-Type': 'text/event-stream' } },
      ),
    ) as unknown as typeof fetch;

    const chunks: Array<{ delta: string; done: boolean }> = [];
    for await (const chunk of new OpenAiAdapter().streamChat({
      model: 'o4-mini',
      messages: [{ role: 'user', content: 'hi' }],
    })) {
      chunks.push(chunk);
      if (chunk.done) break;
    }

    expect(chunks.filter((c) => !c.done)).toEqual([]);
    expect(chunks[chunks.length - 1]?.done).toBe(true);
  });

  it('still delivers real content after empty chunks', async () => {
    globalThis.fetch = jest.fn(async () =>
      new Response(
        'data: {"choices":[{"delta":{},"finish_reason":null}]}\n\n' +
          'data: {"choices":[{"delta":{"content":"hello"},"finish_reason":null}]}\n\n' +
          'data: {"choices":[{"delta":{},"finish_reason":"stop"}]}\n\n',
        { status: 200, headers: { 'Content-Type': 'text/event-stream' } },
      ),
    ) as unknown as typeof fetch;

    const chunks: Array<{ delta: string; done: boolean }> = [];
    for await (const chunk of new OpenAiAdapter().streamChat({
      model: 'gpt-4o-mini',
      messages: [{ role: 'user', content: 'hi' }],
    })) {
      chunks.push(chunk);
      if (chunk.done) break;
    }

    expect(chunks.filter((c) => !c.done).map((c) => c.delta).join('')).toBe('hello');
  });
});
