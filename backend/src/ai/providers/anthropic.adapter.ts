/**
 * BlablaX — Anthropic (Claude) adapter.
 *
 * Endpoint: POST https://api.anthropic.com/v1/messages
 * Auth:    `x-api-key` from env `ANTHROPIC_API_KEY` (backend only),
 *          plus the `anthropic-version` header (pinned below).
 * Streaming: `stream: true` SSE with event types (`content_block_delta`,
 * `message_delta`, `message_stop`). Tool use arrives as input_json deltas.
 *
 * Anthropic's API uses `max_tokens` (required) and a separate `system`
 * prompt, unlike OpenAI's chat format — the mapping lives here, not in
 * the gateway, so callers stay provider-agnostic.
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

const BASE_URL = 'https://api.anthropic.com/v1';
const ENV_VAR = 'ANTHROPIC_API_KEY';
const ANTHROPIC_VERSION = '2023-06-01';

export const ANTHROPIC_MODELS: AiModelInfo[] = [
  { id: 'claude-sonnet-4-5', provider: 'anthropic', displayName: 'Claude Sonnet 4.5', contextWindow: 200_000, maxOutputTokens: 8192, supportsStreaming: true, supportsVision: true, supportsTools: true, inputPricePer1k: 0.003, outputPricePer1k: 0.015, premium: false, enabled: true },
  { id: 'claude-opus-4-1', provider: 'anthropic', displayName: 'Claude Opus 4.1', contextWindow: 200_000, maxOutputTokens: 8192, supportsStreaming: true, supportsVision: true, supportsTools: true, inputPricePer1k: 0.015, outputPricePer1k: 0.075, premium: true, enabled: true },
  { id: 'claude-haiku-4-5', provider: 'anthropic', displayName: 'Claude Haiku 4.5', contextWindow: 200_000, maxOutputTokens: 8192, supportsStreaming: true, supportsVision: true, supportsTools: true, inputPricePer1k: 0.001, outputPricePer1k: 0.005, premium: false, enabled: true },
];

export class AnthropicAdapter implements IAiProvider {
  readonly name = 'anthropic';

  isConfigured(): boolean {
    return Boolean(process.env[ENV_VAR]);
  }

  private apiKey(): string {
    const key = process.env[ENV_VAR];
    if (!key) throw new ProviderKeyMissingError(this.name, ENV_VAR);
    return key;
  }

  async listModels(): Promise<AiModelInfo[]> {
    return ANTHROPIC_MODELS.filter((m) => m.enabled);
  }

  async supportsModel(modelId: string): Promise<boolean> {
    return ANTHROPIC_MODELS.some((m) => m.id === modelId && m.enabled);
  }

  private splitSystem(req: ChatRequest): { system?: string; messages: Array<{ role: 'user' | 'assistant'; content: string }> } {
    const system = req.messages
      .filter((m) => m.role === 'system')
      .map((m) => m.content)
      .join('\n\n');
    const messages = req.messages
      .filter((m) => m.role === 'user' || m.role === 'assistant')
      .map((m) => ({ role: m.role as 'user' | 'assistant', content: m.content }));
    return { system: system || undefined, messages };
  }

  private buildBody(req: ChatRequest, stream: boolean) {
    const { system, messages } = this.splitSystem(req);
    return {
      model: req.model,
      system,
      messages,
      max_tokens: req.maxTokens ?? 4096,
      temperature: req.temperature,
      stop_sequences: req.stop,
      tools: req.tools?.map((t) => ({ name: t.name, description: t.description, input_schema: t.parameters })),
      stream,
    };
  }

  async chat(req: ChatRequest): Promise<ChatResponse> {
    const res = await fetchWithTimeout(`${BASE_URL}/messages`, {
      method: 'POST',
      headers: {
        'x-api-key': this.apiKey(),
        'anthropic-version': ANTHROPIC_VERSION,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify(this.buildBody(req, false)),
    });
    if (!res.ok) {
      throw new ProviderRequestError(
        `Anthropic chat failed (${res.status}): ${await readErrorBody(res)}`,
        res.status,
      );
    }
    const data = (await res.json()) as {
      content: Array<{ type: string; text?: string; id?: string; name?: string; input?: unknown }>;
      usage?: { input_tokens: number; output_tokens: number };
      model: string;
      stop_reason?: string;
    };
    const text = data.content.filter((b) => b.type === 'text').map((b) => b.text ?? '').join('');
    const toolCalls = data.content
      .filter((b) => b.type === 'tool_use')
      .map((b) => ({ id: b.id ?? '', name: b.name ?? '', arguments: JSON.stringify(b.input ?? {}) }));
    const usage: TokenUsage = data.usage
      ? { promptTokens: data.usage.input_tokens, completionTokens: data.usage.output_tokens, totalTokens: data.usage.input_tokens + data.usage.output_tokens }
      : { promptTokens: estimateTokens(req.messages.map((m) => m.content).join('\n')), completionTokens: estimateTokens(text), totalTokens: 0 };
    if (!data.usage) usage.totalTokens = usage.promptTokens + usage.completionTokens;
    return {
      model: data.model ?? req.model,
      provider: this.name,
      content: text,
      toolCalls,
      usage,
      failoverUsed: false,
      finishReason: data.stop_reason === 'tool_use' ? 'tool_calls' : data.stop_reason === 'max_tokens' ? 'length' : 'stop',
    };
  }

  async *streamChat(req: ChatRequest): AsyncGenerator<StreamChunk> {
    const res = await fetchWithTimeout(
      `${BASE_URL}/messages`,
      {
        method: 'POST',
        headers: {
          'x-api-key': this.apiKey(),
          'anthropic-version': ANTHROPIC_VERSION,
          'Content-Type': 'application/json',
          Accept: 'text/event-stream',
        },
        body: JSON.stringify(this.buildBody(req, true)),
      },
      120_000,
    );
    if (!res.ok || !res.body) {
      throw new ProviderRequestError(
        `Anthropic stream failed (${res.status}): ${await readErrorBody(res)}`,
        res.status,
      );
    }
    // Anthropic SSE frames carry an `event:` line before each `data:` line;
    // parseSseStream yields the data payloads; the event type is lost, so we
    // discriminate on the JSON shape instead.
    let toolJson = '';
    let toolName = '';
    let toolId = '';
    let usage: TokenUsage | undefined;
    for await (const payload of parseSseStream(res.body)) {
      let data: { type?: string; delta?: { type?: string; text?: string; partial_json?: string }; usage?: { input_tokens: number; output_tokens: number }; content_block?: { type?: string; id?: string; name?: string } };
      try {
        data = JSON.parse(payload);
      } catch {
        continue;
      }
      if (data.type === 'message_start' && data.usage) {
        usage = { promptTokens: data.usage.input_tokens, completionTokens: 0, totalTokens: data.usage.input_tokens };
      } else if (data.type === 'content_block_start' && data.content_block?.type === 'tool_use') {
        toolId = data.content_block.id ?? '';
        toolName = data.content_block.name ?? '';
        toolJson = '';
      } else if (data.type === 'content_block_delta' && data.delta?.type === 'text_delta') {
        // Same empty-delta rule as CompatibleAdapter: an empty text
        // delta is skipped so the stream never floods the client with
        // empty non-done frames. Only the final done chunk may be empty.
        const text = data.delta.text ?? '';
        if (text === '') continue;
        yield { delta: text, done: false };
      } else if (data.type === 'content_block_delta' && data.delta?.type === 'input_json_delta') {
        toolJson += data.delta.partial_json ?? '';
      } else if (data.type === 'message_delta' && data.usage) {
        usage = {
          promptTokens: usage?.promptTokens ?? 0,
          completionTokens: data.usage.output_tokens,
          totalTokens: (usage?.promptTokens ?? 0) + data.usage.output_tokens,
        };
      } else if (data.type === 'message_stop') {
        const toolCalls = toolName ? [{ id: toolId, name: toolName, arguments: toolJson }] : undefined;
        yield { delta: '', toolCalls, usage, done: true };
        return;
      }
    }
    yield { delta: '', usage, done: true };
  }

  async healthCheck(): Promise<ProviderHealth> {
    const started = Date.now();
    try {
      // Anthropic has no public unauthenticated ping; a minimal models call
      // is avoided — instead validate the key with a tiny request only when
      // explicitly probed. Here we only check key presence to avoid cost.
      const keyConfigured = Boolean(process.env[ENV_VAR]);
      return { provider: this.name, ok: keyConfigured, latencyMs: Date.now() - started, error: keyConfigured ? undefined : 'ANTHROPIC_API_KEY missing', checkedAt: new Date() };
    } catch (err) {
      return { provider: this.name, ok: false, error: (err as Error).message, checkedAt: new Date() };
    }
  }
}
