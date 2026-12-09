/**
 * BlablaX — OpenAI-compatible adapter.
 *
 * Covers "other compatible hosted model providers" and self-hosted models
 * exposed through an OpenAI-compatible inference API (e.g. vLLM, Ollama
 * with OpenAI compatibility, LM Studio, Together, Groq, Mistral, DeepSeek).
 *
 * Configuration (backend env only, never in a client):
 *   COMPATIBLE_AI_BASE_URL — e.g. https://api.together.xyz/v1  (no trailing slash)
 *   COMPATIBLE_AI_API_KEY  — provider key (may be a dummy value for local Ollama)
 *   COMPATIBLE_AI_MODELS   — optional JSON list of model ids to advertise,
 *                            e.g. ["llama-3.3-70b","qwen2.5-72b"]
 *
 * The wire protocol is the OpenAI chat-completions protocol, so this
 * adapter delegates the HTTP work to OpenAiAdapter's protocol shape via
 * a small local implementation against the configured base URL, rather
 * than importing OpenAI's key handling (which must stay OpenAI-only).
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

export interface CompatibleAdapterConfig {
  /** Adapter name registered in the gateway (default 'compatible'). */
  name?: string;
  /** Fixed base URL. When omitted, COMPATIBLE_AI_BASE_URL is read instead. */
  baseUrl?: string;
  /** Env var holding the API key (default 'COMPATIBLE_AI_API_KEY'). */
  apiKeyEnvVar?: string;
  /** Fixed model ids to advertise. When omitted, COMPATIBLE_AI_MODELS / live fetch is used. */
  models?: string[];
  /**
   * Set false for local servers that need no auth (e.g. Ollama).
   * The adapter then sends the literal bearer value 'ollama' — a
   * placeholder, NOT a credential — instead of throwing when no key
   * is configured. Never set this for a hosted provider.
   */
  requiresApiKey?: boolean;
}

export class CompatibleAdapter implements IAiProvider {
  readonly name: string;
  private readonly config: CompatibleAdapterConfig;

  constructor(config: CompatibleAdapterConfig = {}) {
    this.name = config.name ?? 'compatible';
    this.config = config;
  }

  isConfigured(): boolean {
    // A key-based provider needs its key AND a base URL (fixed in the
    // config for Groq/OpenRouter, or COMPATIBLE_AI_BASE_URL for a
    // generic compatible server). A keyless provider only needs a base
    // URL — but see OllamaAdapter: a localhost default is not a real
    // deployment, so it overrides this.
    const baseConfigured = Boolean(this.config.baseUrl ?? process.env.COMPATIBLE_AI_BASE_URL);
    if (this.config.requiresApiKey === false) return baseConfigured;
    const envVar = this.config.apiKeyEnvVar ?? 'COMPATIBLE_AI_API_KEY';
    return baseConfigured && Boolean(process.env[envVar]);
  }

  private baseUrl(): string {
    const url = this.config.baseUrl ?? process.env.COMPATIBLE_AI_BASE_URL;
    if (!url) {
      throw new ProviderKeyMissingError(this.name, 'COMPATIBLE_AI_BASE_URL');
    }
    return url.replace(/\/$/, '');
  }

  private apiKey(): string {
    if (this.config.requiresApiKey === false) return 'ollama'; // local-only placeholder, not a credential
    const envVar = this.config.apiKeyEnvVar ?? 'COMPATIBLE_AI_API_KEY';
    const key = process.env[envVar];
    if (!key) throw new ProviderKeyMissingError(this.name, envVar);
    return key;
  }

  /** Model catalogue: admin-configured via env, or fetched from `{base}/models`. */
  async listModels(): Promise<AiModelInfo[]> {
    if (this.config.models) return this.config.models.map((id) => this.modelInfo(id));
    const configured = process.env.COMPATIBLE_AI_MODELS;
    if (configured) {
      try {
        const ids = JSON.parse(configured) as string[];
        return ids.map((id) => this.modelInfo(id));
      } catch {
        // Fall through to a live fetch; a malformed env list must not crash the gateway.
      }
    }
    try {
      const res = await fetchWithTimeout(`${this.baseUrl()}/models`, {
        headers: { Authorization: `Bearer ${this.apiKey()}` },
      }, 10_000);
      if (!res.ok) return [];
      const data = (await res.json()) as { data?: Array<{ id: string }> };
      return (data.data ?? []).map((m) => this.modelInfo(m.id));
    } catch {
      return [];
    }
  }

  protected modelInfo(id: string): AiModelInfo {
    return {
      id,
      provider: this.name,
      displayName: id,
      contextWindow: 32_768,
      maxOutputTokens: 4096,
      supportsStreaming: true,
      supportsVision: false,
      supportsTools: true,
      // Self-hosted / compatible pricing is admin-configured; 0 = unpriced (track tokens only).
      inputPricePer1k: Number(process.env.COMPATIBLE_AI_INPUT_PRICE_PER_1K ?? 0),
      outputPricePer1k: Number(process.env.COMPATIBLE_AI_OUTPUT_PRICE_PER_1K ?? 0),
      premium: false,
      enabled: true,
    };
  }

  async supportsModel(modelId: string): Promise<boolean> {
    const models = await this.listModels();
    return models.some((m) => m.id === modelId);
  }

  private body(req: ChatRequest, stream: boolean) {
    return {
      model: req.model,
      messages: req.messages.map((m) => ({ role: m.role, content: m.content })),
      temperature: req.temperature,
      max_tokens: req.maxTokens,
      stop: req.stop,
      tools: req.tools?.map((t) => ({
        type: 'function' as const,
        function: { name: t.name, description: t.description, parameters: t.parameters },
      })),
      stream,
      ...(stream ? { stream_options: { include_usage: true } } : {}),
    };
  }

  async chat(req: ChatRequest): Promise<ChatResponse> {
    const res = await fetchWithTimeout(`${this.baseUrl()}/chat/completions`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${this.apiKey()}`, 'Content-Type': 'application/json' },
      body: JSON.stringify(this.body(req, false)),
    });
    if (!res.ok) {
      throw new ProviderRequestError(
        `Compatible provider chat failed (${res.status}): ${await readErrorBody(res)}`,
        res.status,
      );
    }
    const data = (await res.json()) as {
      choices?: Array<{ message: { content?: string | null; tool_calls?: Array<{ id: string; function: { name: string; arguments: string } }> }; finish_reason?: string }>;
      error?: { message?: string; code?: number | string };
      usage?: { prompt_tokens: number; completion_tokens: number; total_tokens: number };
      model: string;
    };
    // OpenRouter (and other OpenAI-compatible gateways) can answer
    // 200 OK with a top-level `error` object instead of `choices`:
    // once the gateway has accepted the request, an upstream failure
    // arrives in the body, not as a status code. The old code read
    // `data.choices[0]` unguarded, so that shape threw a status-less
    // TypeError — which the controller could only surface as the
    // generic 502 "AI gateway error" (openrouter/free incident,
    // 2026-12-09: every call failed that way). Surface the
    // provider's own error as a ProviderRequestError instead, so it
    // is failover-eligible (502) and the chain error names the real
    // cause. A 200 with no choices at all is the same class of
    // provider anomaly, not an empty success.
    const upstreamError = data.error;
    if (upstreamError) {
      throw new ProviderRequestError(
        `Compatible provider chat failed (upstream error): ${upstreamError.message ?? 'unknown error'}`,
        typeof upstreamError.code === 'number' ? upstreamError.code : 502,
      );
    }
    const choice = data.choices?.[0];
    if (!choice) {
      throw new ProviderRequestError('Compatible provider chat returned no choices', 502);
    }
    const content = choice?.message?.content ?? '';
    const usage: TokenUsage = data.usage
      ? { promptTokens: data.usage.prompt_tokens, completionTokens: data.usage.completion_tokens, totalTokens: data.usage.total_tokens }
      : { promptTokens: estimateTokens(req.messages.map((m) => m.content).join('\n')), completionTokens: estimateTokens(content), totalTokens: 0 };
    if (!data.usage) usage.totalTokens = usage.promptTokens + usage.completionTokens;
    return {
      model: data.model ?? req.model,
      provider: this.name,
      content,
      toolCalls: (choice?.message?.tool_calls ?? []).map((tc) => ({ id: tc.id, name: tc.function.name, arguments: tc.function.arguments })),
      usage,
      failoverUsed: false,
      finishReason: choice?.finish_reason === 'tool_calls' ? 'tool_calls' : choice?.finish_reason === 'length' ? 'length' : 'stop',
    };
  }

  async *streamChat(req: ChatRequest): AsyncGenerator<StreamChunk> {
    const res = await fetchWithTimeout(
      `${this.baseUrl()}/chat/completions`,
      {
        method: 'POST',
        headers: { Authorization: `Bearer ${this.apiKey()}`, 'Content-Type': 'application/json', Accept: 'text/event-stream' },
        body: JSON.stringify(this.body(req, true)),
      },
      120_000,
    );
    if (!res.ok || !res.body) {
      throw new ProviderRequestError(
        `Compatible provider stream failed (${res.status}): ${await readErrorBody(res)}`,
        res.status,
      );
    }
    for await (const payload of parseSseStream(res.body)) {
      if (payload === '[DONE]') break;
      let data: { choices?: Array<{ delta?: { content?: string | null; reasoning_content?: string | null; tool_calls?: Array<{ index: number; id?: string; function?: { name?: string; arguments?: string } }> }; finish_reason?: string | null }>; usage?: { prompt_tokens: number; completion_tokens: number; total_tokens: number }; error?: { message?: string; code?: number | string } };
      try {
        data = JSON.parse(payload);
      } catch {
        continue;
      }
      // Same 200-with-error shape as chat(): an upstream failure can
      // arrive as an SSE `error` frame instead of a status code. It
      // used to be skipped as an empty frame, ending the stream with
      // an empty success; now it fails honestly (and failover-eligible).
      const upstreamError = data.error;
      if (upstreamError) {
        throw new ProviderRequestError(
          `Compatible provider stream failed (upstream error): ${upstreamError.message ?? 'unknown error'}`,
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
      // Reasoning-only chunks (e.g. gpt-oss emits `reasoning_content`
      // with no `content` while it "thinks") carry no visible text:
      // skip them instead of yielding an empty frame the client ignores
      // (the old code flooded the stream with `{"delta":"","done":false}`
      // and the user saw nothing for a long time). Reasoning is never
      // surfaced as content. Only the final done chunk may be empty.
      if (!done && text === '' && toolCalls.length === 0 && !usage) continue;
      yield { delta: text, toolCalls: toolCalls.length ? toolCalls : undefined, usage, done };
      if (done) break;
    }
    yield { delta: '', done: true };
  }

  async healthCheck(): Promise<ProviderHealth> {
    const started = Date.now();
    try {
      const res = await fetchWithTimeout(`${this.baseUrl()}/models`, {
        headers: { Authorization: `Bearer ${this.apiKey()}` },
      }, 10_000);
      return { provider: this.name, ok: res.ok, latencyMs: Date.now() - started, checkedAt: new Date() };
    } catch (err) {
      return { provider: this.name, ok: false, latencyMs: Date.now() - started, error: (err as Error).message, checkedAt: new Date() };
    }
  }
}
