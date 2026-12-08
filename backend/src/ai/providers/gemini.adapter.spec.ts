/**
 * BlablaX — GeminiAdapter streaming spec: empty-delta suppression.
 *
 * Same rule as CompatibleAdapter (see compatible.adapter.spec.ts):
 * chunks with no text, no tool calls and no usage must be skipped so
 * the stream never floods the client with empty non-done frames.
 * Only the final done chunk may be empty.
 * No live provider call is made: global fetch is mocked with canned SSE.
 */
import { GeminiAdapter } from './gemini.adapter';

describe('GeminiAdapter.streamChat empty-delta suppression', () => {
  let originalFetch: typeof fetch;
  let savedKey: string | undefined;

  beforeEach(() => {
    originalFetch = globalThis.fetch;
    savedKey = process.env.GEMINI_API_KEY;
    process.env.GEMINI_API_KEY = 'test-gemini-key';
  });

  afterEach(() => {
    globalThis.fetch = originalFetch;
    if (savedKey === undefined) delete process.env.GEMINI_API_KEY;
    else process.env.GEMINI_API_KEY = savedKey;
  });

  it('yields ZERO non-done frames for an empty-text stream', async () => {
    globalThis.fetch = jest.fn(async () =>
      new Response(
        'data: {"candidates":[{"content":{"parts":[{"text":""}]}}]}\n\n' +
          'data: {"candidates":[{"content":{"parts":[]}}]}\n\n' +
          'data: {"candidates":[{"content":{"parts":[{"text":""}]},"finishReason":"STOP"}]}\n\n',
        { status: 200, headers: { 'Content-Type': 'text/event-stream' } },
      ),
    ) as unknown as typeof fetch;

    const chunks: Array<{ delta: string; done: boolean }> = [];
    for await (const chunk of new GeminiAdapter().streamChat({
      model: 'gemini-2.5-flash',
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
        'data: {"candidates":[{"content":{"parts":[{"text":""}]}}]}\n\n' +
          'data: {"candidates":[{"content":{"parts":[{"text":"مرحبا"}]}}]}\n\n' +
          'data: {"candidates":[{"content":{"parts":[{"text":""}]},"finishReason":"STOP"}]}\n\n',
        { status: 200, headers: { 'Content-Type': 'text/event-stream' } },
      ),
    ) as unknown as typeof fetch;

    const chunks: Array<{ delta: string; done: boolean }> = [];
    for await (const chunk of new GeminiAdapter().streamChat({
      model: 'gemini-2.5-flash',
      messages: [{ role: 'user', content: 'hi' }],
    })) {
      chunks.push(chunk);
      if (chunk.done) break;
    }

    expect(chunks.filter((c) => !c.done).map((c) => c.delta).join('')).toBe('مرحبا');
  });
});
