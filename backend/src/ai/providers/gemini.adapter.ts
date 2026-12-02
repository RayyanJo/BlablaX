/**
 * BlablaX — Google Gemini adapter.
 *
 * Endpoints (v1beta):
 *   POST https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent
 *   POST https://generativelanguage.googleapis.com/v1beta/models/{model}:streamGenerateContent?alt=sse
 * Auth:    API key from env `GEMINI_API_KEY` (backend only), sent as
 *          `x-goog-api-key` header (never as a client-side query param).
 * Streaming: SSE (`alt=sse`) with `candidates[].content.parts[].text` deltas.
 *
 * Gemini's `contents` use `role: "user" | "model"` and a `systemInstruction`
 * field — again, the mapping lives in this adapter only.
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

const BASE_URL = 'https://generativelanguage.googleapis.com/v1beta';
const ENV_VAR = 'GEMINI_API_KEY';
/** Legacy alias (also read by src/config/configuration.ts). */
const ENV_VAR_ALIAS = 'GOOGLE_GEMINI_API_KEY';

export const GEMINI_MODELS: AiModelInfo[] = [
  { id: 'gemini-2.5-flash', provider: 'gemini', displayName: 'Gemini 2.5 Flash', contextWindow: 1_048_576, maxOutputTokens: 65_536, supportsStreaming: true, supportsVision: true, supportsTools: true, inputPricePer1k: 0.0003, outputPricePer1k: 0.0025, premium: false, enabled: true },
  { id: 'gemini-2.5-pro', provider: 'gemini', displayName: 'Gemini 2.5 Pro', contextWindow: 1_048_576, maxOutputTokens: 65_536, supportsStreaming: true, supportsVision: true, supportsTools: true, inputPricePer1k: 0.00125, outputPricePer1k: 0.01, premium: true, enabled: true },
  // Free-tier fallback (research 2026-12-01): Gemini 3.8 Flash, 1M context,
  // function calling + multimodal. Price 0 = free-tier usage, tracked
  // but never billed. NOTE: the free quota for this model is scarce
  // and Google no longer publishes a fixed table — treat it as a
  // reserve, not a primary (see docs/FREE_TIER_SETUP.md). The model id
  // itself has NOT been verified against a live call (no key exists);
  // if Google renames it, update this id and the free-tier chain.
  { id: 'gemini-3.8-flash', provider: 'gemini', displayName: 'Gemini 3.8 Flash (free-tier fallback)', contextWindow: 1_048_576, maxOutputTokens: 65_536, supportsStreaming: true, supportsVision: true, supportsTools: true, inputPricePer1k: 0, outputPricePer1k: 0, premium: false, enabled: true },
];

export class GeminiAdapter implements IAiProvider {
  readonly name = 'gemini';

  private apiKey(): string {
    const key = process.env[ENV_VAR] ?? process.env[ENV_VAR_ALIAS];
    if (!key) throw new ProviderKeyMissingError(this.name, ENV_VAR);
    return key;
  }

  async listModels(): Promise<AiModelInfo[]> {
    return GEMINI_MODELS.filter((m) => m.enabled);
  }

  async supportsModel(modelId: string): Promise<boolean> {
    return GEMINI_MODELS.some((m) => m.id === modelId && m.enabled);
  }

  private buildBody(req: ChatRequest) {
    const system = req.messages.filter((m) => m.role === 'system').map((m) => m.content).join('\n\n');
    const contents = req.messages
      .filter((m) => m.role !== 'system')
      .map((m) => ({
        role: m.role === 'assistant' ? 'model' : 'user',
        parts: [{ text: m.content }],
      }));
    return {
      systemInstruction: system ? { parts: [{ text: system }] } : undefined,
      contents,
      generationConfig: {
        temperature: req.temperature,
        maxOutputTokens: req.maxTokens,
        stopSequences: req.stop,
      },
      tools: req.tools?.length
        ? [{ functionDeclarations: req.tools.map((t) => ({ name: t.name, description: t.description, parameters: t.parameters })) }]
        : undefined,
    };
  }

  private extractText(data: { candidates?: Array<{ content?: { parts?: Array<{ text?: string; functionCall?: { name: string; args: unknown } }> }; finishReason?: string }> }): { text: string; toolCalls: Array<{ id: string; name: string; arguments: string }>; finishReason: string } {
    const candidate = data.candidates?.[0];
    const parts = candidate?.content?.parts ?? [];
    const text = parts.map((p) => p.text ?? '').join('');
    const toolCalls = parts
      .filter((p) => p.functionCall)
      .map((p, i) => ({ id: `gemini-${i}`, name: p.functionCall!.name, arguments: JSON.stringify(p.functionCall!.args ?? {}) }));
    return { text, toolCalls, finishReason: candidate?.finishReason ?? 'STOP' };
  }

  async chat(req: ChatRequest): Promise<ChatResponse> {
    const res = await fetchWithTimeout(
      `${BASE_URL}/models/${encodeURIComponent(req.model)}:generateContent`,
      {
        method: 'POST',
        headers: { 'x-goog-api-key': this.apiKey(), 'Content-Type': 'application/json' },
        body: JSON.stringify(this.buildBody(req)),
      },
    );
    if (!res.ok) {
      throw new ProviderRequestError(
        `Gemini chat failed (${res.status}): ${await readErrorBody(res)}`,
        res.status,
      );
    }
    const data = (await res.json()) as {
      candidates?: Array<{ content?: { parts?: Array<{ text?: string; functionCall?: { name: string; args: unknown } }> }; finishReason?: string }>;
      usageMetadata?: { promptTokenCount: number; candidatesTokenCount: number; totalTokenCount: number };
    };
    const { text, toolCalls, finishReason } = this.extractText(data);
    const usage: TokenUsage = data.usageMetadata
      ? { promptTokens: data.usageMetadata.promptTokenCount, completionTokens: data.usageMetadata.candidatesTokenCount, totalTokens: data.usageMetadata.totalTokenCount }
      : { promptTokens: estimateTokens(req.messages.map((m) => m.content).join('\n')), completionTokens: estimateTokens(text), totalTokens: 0 };
    if (!data.usageMetadata) usage.totalTokens = usage.promptTokens + usage.completionTokens;
    return {
      model: req.model,
      provider: this.name,
      content: text,
      toolCalls,
      usage,
      failoverUsed: false,
      finishReason: finishReason === 'MAX_TOKENS' ? 'length' : toolCalls.length ? 'tool_calls' : 'stop',
    };
  }

  async *streamChat(req: ChatRequest): AsyncGenerator<StreamChunk> {
    const res = await fetchWithTimeout(
      `${BASE_URL}/models/${encodeURIComponent(req.model)}:streamGenerateContent?alt=sse`,
      {
        method: 'POST',
        headers: { 'x-goog-api-key': this.apiKey(), 'Content-Type': 'application/json', Accept: 'text/event-stream' },
        body: JSON.stringify(this.buildBody(req)),
      },
      120_000,
    );
    if (!res.ok || !res.body) {
      throw new ProviderRequestError(
        `Gemini stream failed (${res.status}): ${await readErrorBody(res)}`,
        res.status,
      );
    }
    let usage: TokenUsage | undefined;
    for await (const payload of parseSseStream(res.body)) {
      let data: { candidates?: Array<{ content?: { parts?: Array<{ text?: string; functionCall?: { name: string; args: unknown } }> }; finishReason?: string }>; usageMetadata?: { promptTokenCount: number; candidatesTokenCount: number; totalTokenCount: number } };
      try {
        data = JSON.parse(payload);
      } catch {
        continue;
      }
      const { text, toolCalls } = this.extractText(data);
      if (data.usageMetadata) {
        usage = { promptTokens: data.usageMetadata.promptTokenCount, completionTokens: data.usageMetadata.candidatesTokenCount, totalTokens: data.usageMetadata.totalTokenCount };
      }
      const done = data.candidates?.[0]?.finishReason != null;
      yield { delta: text, toolCalls: toolCalls.length ? toolCalls : undefined, usage, done };
      if (done) break;
    }
    yield { delta: '', usage, done: true };
  }

  async healthCheck(): Promise<ProviderHealth> {
    const started = Date.now();
    const keyConfigured = Boolean(process.env[ENV_VAR] ?? process.env[ENV_VAR_ALIAS]);
    return { provider: this.name, ok: keyConfigured, latencyMs: Date.now() - started, error: keyConfigured ? undefined : 'GEMINI_API_KEY missing', checkedAt: new Date() };
  }
}
