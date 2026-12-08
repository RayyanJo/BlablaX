/**
 * BlablaX — AnthropicAdapter streaming spec: empty-delta suppression.
 *
 * Same rule as CompatibleAdapter (see compatible.adapter.spec.ts):
 * an empty `text_delta` must be skipped so the stream never floods
 * the client with empty non-done frames. Only the final done chunk
 * (from `message_stop`) may be empty.
 * No live provider call is made: global fetch is mocked with canned SSE.
 */
import { AnthropicAdapter } from './anthropic.adapter';

describe('AnthropicAdapter.streamChat empty-delta suppression', () => {
  let originalFetch: typeof fetch;
  let savedKey: string | undefined;

  beforeEach(() => {
    originalFetch = globalThis.fetch;
    savedKey = process.env.ANTHROPIC_API_KEY;
    process.env.ANTHROPIC_API_KEY = 'sk-ant-test';
  });

  afterEach(() => {
    globalThis.fetch = originalFetch;
    if (savedKey === undefined) delete process.env.ANTHROPIC_API_KEY;
    else process.env.ANTHROPIC_API_KEY = savedKey;
  });

  it('skips empty text_delta frames but still delivers real text', async () => {
    globalThis.fetch = jest.fn(async () =>
      new Response(
        'data: {"type":"message_start","usage":{"input_tokens":5}}\n\n' +
          'data: {"type":"content_block_delta","delta":{"type":"text_delta","text":""}}\n\n' +
          'data: {"type":"content_block_delta","delta":{"type":"text_delta","text":"hi"}}\n\n' +
          'data: {"type":"message_stop"}\n\n',
        { status: 200, headers: { 'Content-Type': 'text/event-stream' } },
      ),
    ) as unknown as typeof fetch;

    const chunks: Array<{ delta: string; done: boolean }> = [];
    for await (const chunk of new AnthropicAdapter().streamChat({
      model: 'claude-haiku-4-5',
      messages: [{ role: 'user', content: 'hi' }],
    })) {
      chunks.push(chunk);
      if (chunk.done) break;
    }

    expect(chunks.filter((c) => !c.done).map((c) => c.delta)).toEqual(['hi']);
    expect(chunks[chunks.length - 1]?.done).toBe(true);
  });
});
