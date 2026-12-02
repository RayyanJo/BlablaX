/**
 * BlablaX — AI Gateway: shared streaming helpers.
 *
 * SSE (Server-Sent Events) parsing shared by the OpenAI-compatible,
 * Anthropic and Gemini adapters. Kept provider-agnostic: each adapter
 * supplies its own line -> delta mapping.
 */

/** Iterate `data: ...` payloads out of an SSE byte stream. */
export async function* parseSseStream(
  stream: ReadableStream<Uint8Array>,
): AsyncGenerator<string> {
  const reader = stream.getReader();
  const decoder = new TextDecoder();
  let buffer = '';
  try {
    for (;;) {
      const { done, value } = await reader.read();
      if (done) break;
      buffer += decoder.decode(value, { stream: true });
      let idx: number;
      while ((idx = buffer.indexOf('\n\n')) !== -1) {
        const eventBlock = buffer.slice(0, idx);
        buffer = buffer.slice(idx + 2);
        for (const line of eventBlock.split('\n')) {
          const trimmed = line.trim();
          if (trimmed.startsWith('data:')) {
            yield trimmed.slice('data:'.length).trim();
          }
        }
      }
    }
    // Flush any trailing event without a blank-line terminator.
    const tail = buffer + decoder.decode();
    for (const line of tail.split('\n')) {
      const trimmed = line.trim();
      if (trimmed.startsWith('data:')) yield trimmed.slice('data:'.length).trim();
    }
  } finally {
    reader.releaseLock();
  }
}

/** Read a non-streaming error body without leaking secrets into logs. */
export async function readErrorBody(res: Response): Promise<string> {
  try {
    const text = await res.text();
    // Truncate: provider error bodies can be large; never include keys.
    return text.slice(0, 1000);
  } catch {
    return `<unreadable error body>`;
  }
}

export function isRetryableStatus(status: number): boolean {
  return status === 429 || status === 408 || status >= 500;
}

/** Abortable fetch with a default timeout so a hung provider cannot hang the gateway. */
export async function fetchWithTimeout(
  input: string,
  init: RequestInit,
  timeoutMs = 60_000,
): Promise<Response> {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), timeoutMs);
  try {
    return await fetch(input, { ...init, signal: controller.signal });
  } finally {
    clearTimeout(timer);
  }
}
