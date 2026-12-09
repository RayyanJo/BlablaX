/**
 * BlablaX — OpenAI adapter.
 *
 * Endpoint: POST https://api.openai.com/v1/chat/completions
 * Auth:    Bearer token from env `OPENAI_API_KEY` (backend only).
 * Streaming: `stream: true` SSE, `data: [DONE]` terminates.
 *
 * No API keys are committed or defaulted. If the key is missing the
 * adapter throws ProviderKeyMissingError at call time (not at import
 * time, so the app can boot without every provider configured).
 */
import {
  AiModelInfo,
  ChatRequest,
  ChatResponse,
  IAiProvider,
  ProviderKeyMissingError,
  ProviderRequestError,
  StreamChunk,
  ProviderHealth,
  TokenUsage,
  estimateTokens,
} from './provider.interface';
import { fetchWithTimeout, parseSseStream, readErrorBody } from './sse.util';

const BASE_URL = 'https://api.openai.com/v1';
const ENV_VAR = 'OPENAI_API_KEY';

/** Admin-configured catalogue. Prices are defaults; the model registry is the source of truth. */
export const OPENAI_MODELS: AiModelInfo[] = [
  { id: 'gpt-4o', provider: 'openai', displayName: 'GPT-4o', contextWindow: 128_000, maxOutputTokens: 16_384, supportsStreaming: true, supportsVision: true, supportsTools: true, inputPricePer1k: 0.0025, outputPricePer1k: 0.01, premium: false, enabled: true },
  { id: 'gpt-4o-mini', provider: 'openai', displayName: 'GPT-4o mini', contextWindow: 128_000, maxOutputTokens: 16_384, supportsStreaming: true, supportsVision: true, supportsTools: true, inputPricePer1k: 0.00015, outputPricePer1k: 0.0006, premium: false, enabled: true },
  { id: 'o4-mini', provider: 'openai', displayName: 'o4-mini', contextWindow: 200_000, maxOutputTokens: 100_000, supportsStreaming: true, supportsVision: true, supportsTools: true, inputPricePer1k: 0.0011, outputPricePer1k: 0.0044, premium: true, enabled: true },
];

export class OpenAiAdapter implements IAiProvider {
  readonly name = 'openai';

  isConfigured(): boolean {
    return Boolean(process.env[ENV_VAR]);
  }

  private apiKey(): string {
    const key = process.env[ENV_VAR];
    if (!key) throw new ProviderKeyMissingError(this.name, ENV_VAR);
    return key;
  }

  async listModels(): Promise<AiModelInfo[]> {
    return OPENAI_MODELS.filter((m) => m.enabled);
  }

  async supportsModel(modelId: string): Promise<boolean> {
    return OPENAI_MODELS.some((m) => m.id === modelId && m.enabled);
  }

  private toOpenAiMessages(req: ChatRequest) {
    return req.messages.map((m) => {
      if (m.role === 'tool') return { role: 'tool', content: m.content, tool_call_id: m.toolCallId };
      return { role: m.role, content: m.content };
    });
  }

  private toOpenAiTools(req: ChatRequest) {
    return req.tools?.map((t) => ({
      type: 'function' as const,
      function: { name: t.name, description: t.description, parameters: t.parameters },
    }));
  }

  async chat(req: ChatRequest): Promise<ChatResponse> {
    const res = await fetchWithTimeout(
      `${BASE_URL}/chat/completions`,
      {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${this.apiKey()}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          model: req.model,
          messages: this.toOpenAiMessages(req),
          temperature: req.temperature,
          max_tokens: req.maxTokens,
          stop: req.stop,
          tools: this.toOpenAiTools(req),
          stream: false,
        }),
      },
    );
    if (!res.ok) {
      throw new ProviderRequestError(
        `OpenAI chat failed (${res.status}): ${await readErrorBody(res)}`,
        res.status,
      );
    }
    const data = (await res.json()) as {
      choices?: Array<{
        message: { content?: string | null; tool_calls?: Array<{ id: string; function: { name: string; arguments: string } }> };
        finish_reason?: string;
      }>;
      error?: { message?: string; code?: number | string };
      usage?: { prompt_tokens: number; completion_tokens: number; total_tokens: number };
      model: string;
    };
    // Same 200-with-error shape as the compatible adapter (see there
    // for the openrouter/free incident): a top-level `error` object
    // instead of `choices` must surface as a ProviderRequestError,
    // never as a status-less TypeError from an unguarded
    // `data.choices[0]`.
    const upstreamError = data.error;
    if (upstreamError) {
      throw new ProviderRequestError(
        `OpenAI chat failed (upstream error): ${upstreamError.message ?? 'unknown error'}`,
        typeof upstreamError.code === 'number' ? upstreamError.code : 502,
      );
    }
    const choice = data.choices?.[0];
    if (!choice) {
      throw new ProviderRequestError('OpenAI chat returned no choices', 502);
    }
    const content = choice?.message?.content ?? '';
    const usage: TokenUsage = data.usage
      ? { promptTokens: data.usage.prompt_tokens, completionTokens: data.usage.completion_tokens, totalTokens: data.usage.total_tokens }
      : {
          promptTokens: estimateTokens(req.messages.map((m) => m.content).join('\n')),
          completionTokens: estimateTokens(content),
          totalTokens: 0,
        };
    if (!data.usage) usage.totalTokens = usage.promptTokens + usage.completionTokens;
    return {
      model: data.model ?? req.model,
      provider: this.name,
      content,
      toolCalls: (choice?.message?.tool_calls ?? []).map((tc) => ({
        id: tc.id,
        name: tc.function.name,
        arguments: tc.function.arguments,
      })),
      usage,
      failoverUsed: false,
      finishReason:
        choice?.finish_reason === 'tool_calls'
          ? 'tool_calls'
          : choice?.finish_reason === 'length'
            ? 'length'
            : 'stop',
    };
  }

  async *streamChat(req: ChatRequest): AsyncGenerator<StreamChunk> {
    const res = await fetchWithTimeout(
      `${BASE_URL}/chat/completions`,
      {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${this.apiKey()}`,
          'Content-Type': 'application/json',
          Accept: 'text/event-stream',
        },
        body: JSON.stringify({
          model: req.model,
          messages: this.toOpenAiMessages(req),
          temperature: req.temperature,
          max_tokens: req.maxTokens,
          stop: req.stop,
          tools: this.toOpenAiTools(req),
          stream: true,
          stream_options: { include_usage: true },
        }),
      },
      120_000,
    );
    if (!res.ok || !res.body) {
      throw new ProviderRequestError(
        `OpenAI stream failed (${res.status}): ${await readErrorBody(res)}`,
        res.status,
      );
    }
    for await (const payload of parseSseStream(res.body)) {
      if (payload === '[DONE]') break;
      let data: {
        choices?: Array<{ delta?: { content?: string | null; tool_calls?: Array<{ index: number; id?: string; function?: { name?: string; arguments?: string } }> }; finish_reason?: string | null }>;
        usage?: { prompt_tokens: number; completion_tokens: number; total_tokens: number };
        error?: { message?: string; code?: number | string };
      };
      try {
        data = JSON.parse(payload);
      } catch {
        continue; // Skip malformed SSE frames; do not fail the whole stream.
      }
      // Same 200-with-error shape as chat(): an upstream failure can
      // arrive as an SSE `error` frame. Fail honestly instead of
      // skipping it as an empty frame and ending with an empty success.
      const upstreamError = data.error;
      if (upstreamError) {
        throw new ProviderRequestError(
          `OpenAI stream failed (upstream error): ${upstreamError.message ?? 'unknown error'}`,
          typeof upstreamError.code === 'number' ? upstreamError.code : 502,
        );
      }
      const delta = data.choices?.[0]?.delta;
      const usage = data.usage
        ? { promptTokens: data.usage.prompt_tokens, completionTokens: data.usage.completion_tokens, totalTokens: data.usage.total_tokens }
        : undefined;
      const toolCalls = (delta?.tool_calls ?? []).map((tc) => ({
        id: tc.id ?? '',
        name: tc.function?.name ?? '',
        arguments: tc.function?.arguments ?? '',
      }));
      const done = data.choices?.[0]?.finish_reason != null;
      const text = delta?.content ?? '';
      // Same empty-delta rule as CompatibleAdapter: reasoning-only
      // chunks (no `content`, no tool calls, no usage) are skipped so
      // the stream never floods the client with empty non-done frames.
      // Only the final done chunk may be empty.
      if (!done && text === '' && toolCalls.length === 0 && !usage) continue;
      yield { delta: text, toolCalls: toolCalls.length ? toolCalls : undefined, usage, done };
      if (done) break;
    }
    yield { delta: '', done: true };
  }

  async healthCheck(): Promise<ProviderHealth> {
    const started = Date.now();
    try {
      const res = await fetchWithTimeout(`${BASE_URL}/models`, {
        headers: { Authorization: `Bearer ${this.apiKey()}` },
      }, 10_000);
      return { provider: this.name, ok: res.ok, latencyMs: Date.now() - started, checkedAt: new Date() };
    } catch (err) {
      return { provider: this.name, ok: false, latencyMs: Date.now() - started, error: (err as Error).message, checkedAt: new Date() };
    }
  }
}
