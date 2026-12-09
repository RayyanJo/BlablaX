/**
 * BlablaX — AI Gateway: common provider interface.
 *
 * Design principles
 * -----------------
 * 1. Provider-independent: the gateway only ever talks to `IAiProvider`.
 *    Adding a vendor means adding one adapter, never touching callers.
 * 2. Credentials live ONLY on the backend (environment variables).
 *    No provider key is ever sent to, or readable by, a client.
 * 3. E2EE boundary: the gateway must NEVER receive the plaintext of an
 *    end-to-end encrypted conversation unless the user has explicitly
 *    authorised AI access for that conversation (`aiAccessAuthorized`).
 *    See `ai-gateway.service.ts` — the check is enforced there, and
 *    adapters never decrypt anything.
 * 4. Streaming is an async generator of deltas so the controller can
 *    relay Server-Sent Events without buffering a whole reply.
 */

export type AiRole = 'system' | 'user' | 'assistant' | 'tool';

export interface AiMessage {
  role: AiRole;
  /** Plaintext content. MUST NOT be E2EE ciphertext / plaintext without authorisation. */
  content: string;
  /** Optional tool-call payloads, provider-agnostic shape. */
  toolCalls?: AiToolCall[];
  toolCallId?: string;
}

export interface AiToolCall {
  id: string;
  name: string;
  /** JSON-encoded arguments. */
  arguments: string;
}

export interface AiModelInfo {
  /** Provider-local model id, e.g. `gpt-4o`, `claude-sonnet-4-5`. */
  id: string;
  provider: string;
  displayName: string;
  /** Max context window in tokens. */
  contextWindow: number;
  /** Max output tokens per response. */
  maxOutputTokens: number;
  supportsStreaming: boolean;
  supportsVision: boolean;
  supportsTools: boolean;
  /** USD per 1,000 input / output tokens. Admin-configured, never hardcoded prices in billing. */
  inputPricePer1k: number;
  outputPricePer1k: number;
  /** True when the model is only available on paid plans. */
  premium: boolean;
  enabled: boolean;
}

export interface ChatRequest {
  model: string;
  messages: AiMessage[];
  /** 0–2. Defaults to provider default when omitted. */
  temperature?: number;
  maxTokens?: number;
  /** Stop sequences. */
  stop?: string[];
  /** Tools the model may call (gateway validates against the agent allow-list first). */
  tools?: AiToolDefinition[];
  /** Caller-supplied request id for tracing / idempotency. */
  requestId?: string;
  /** True when the source conversation is E2EE. Gateway refuses unless authorised (see below). */
  isE2eeConversation?: boolean;
  /** Explicit, per-conversation user authorisation for AI to see the content. */
  aiAccessAuthorized?: boolean;
}

export interface AiToolDefinition {
  name: string;
  description: string;
  /** JSON Schema for the tool arguments. */
  parameters: Record<string, unknown>;
}

export interface ChatResponse {
  /** Provider-local model id actually used (may differ after failover). */
  model: string;
  provider: string;
  content: string;
  toolCalls: AiToolCall[];
  usage: TokenUsage;
  /** True when the response came from a failover provider. */
  failoverUsed: boolean;
  finishReason: 'stop' | 'length' | 'tool_calls' | 'content_filter' | 'error';
}

export interface TokenUsage {
  promptTokens: number;
  completionTokens: number;
  totalTokens: number;
}

export interface StreamChunk {
  /** Incremental text delta (empty for tool-call / usage-only chunks). */
  delta: string;
  toolCalls?: AiToolCall[];
  /** Present on the final chunk when the provider reports it. */
  usage?: TokenUsage;
  /** Model id that actually served the reply (failover-aware). Present on the final chunk (done:true) — the app reads the serving model from there instead of assuming the requested one. */
  model?: string;
  done: boolean;
}

export interface ProviderHealth {
  provider: string;
  ok: boolean;
  latencyMs?: number;
  error?: string;
  checkedAt: Date;
}

/** Error thrown when a provider adapter has no API key configured. Never log the key. */
export class ProviderKeyMissingError extends Error {
  constructor(provider: string, envVar: string) {
    super(
      `AI provider "${provider}" is not configured: environment variable ${envVar} is missing. ` +
        `Set it on the backend only; never ship provider keys in a client build.`,
    );
    this.name = 'ProviderKeyMissingError';
  }
}

/** Error for non-retryable provider failures (auth, bad request, policy). */
export class ProviderRequestError extends Error {
  readonly status: number;
  readonly retryable: boolean;
  constructor(message: string, status: number) {
    super(message);
    this.name = 'ProviderRequestError';
    this.status = status;
    // 429 / 402 / 5xx / network errors are retryable (and therefore failover-eligible).
    // 402 means the provider cannot serve (quota/billing exhausted) — failing
    // over to the next provider is correct. 400 / 401 / 403 / 404 are not —
    // retrying another model on the same provider won't help, but the gateway
    // may still fail over to a different provider on 429/402/5xx only.
    this.retryable = status === 429 || status === 402 || status >= 500;
  }
}

export interface IAiProvider {
  readonly name: string;
  /** Models this adapter can serve. */
  listModels(): Promise<AiModelInfo[]>;
  /**
   * Cheap, synchronous check: is this provider configured in this
   * deployment (API key / base URL present)? No network call.
   * The gateway uses it in `listModels()` so the app only offers
   * models the gateway can actually serve — an unconfigured provider
   * used to appear in the picker and return an empty reply.
   */
  isConfigured(): boolean;
  supportsModel(modelId: string): Promise<boolean>;
  chat(request: ChatRequest): Promise<ChatResponse>;
  /** Streams deltas; the final chunk has `done: true`. */
  streamChat(request: ChatRequest): AsyncGenerator<StreamChunk>;
  healthCheck(): Promise<ProviderHealth>;
}

/**
 * Rough token estimate used for quota pre-checks and cost estimates
 * BEFORE a provider returns real usage. ~4 chars/token for English text;
 * CJK / Arabic text is denser per token, so this is a lower-bound-style
 * heuristic for reserving quota, reconciled with real usage afterwards.
 * Never use it for billing — billing uses provider-reported usage only.
 */
export function estimateTokens(text: string): number {
  if (!text) return 0;
  return Math.max(1, Math.ceil(text.length / 4));
}

export function estimateMessagesTokens(messages: AiMessage[]): number {
  // ~4 tokens of overhead per message (role / framing).
  return messages.reduce((sum, m) => sum + estimateTokens(m.content) + 4, 0);
}
