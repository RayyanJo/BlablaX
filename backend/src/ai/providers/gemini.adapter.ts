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
  // DISABLED (fix round 2, item 5b — verified 2026-12-09): both Gemini
  // models return 402 on this account ("switched to prepay, credit
  // balance required" — $0 credit) and NEVER actually serve; every
  // call silently fails over to Qwen. They stay in the catalogue with
  // enabled:false so GET /ai/models still lists them and the app's
  // picker can filter them out (and show why), instead of the picker
  // offering a model that can never answer. listModels() below returns
  // them as-is (including enabled:false); supportsModel() and the
  // registry's selectRoute() still refuse them, so no new chat can
  // start on Gemini. Re-enable only after the Gemini billing is fixed
  // (prepay credits topped up) and a live call succeeds.
  { id: 'gemini-2.5-flash', provider: 'gemini', displayName: 'Gemini 2.5 Flash', contextWindow: 1_048_576, maxOutputTokens: 65_536, supportsStreaming: true, supportsVision: true, supportsTools: true, inputPricePer1k: 0.0003, outputPricePer1k: 0.0025, premium: false, enabled: false },
  { id: 'gemini-2.5-pro', provider: 'gemini', displayName: 'Gemini 2.5 Pro', contextWindow: 1_048_576, maxOutputTokens: 65_536, supportsStreaming: true, supportsVision: true, supportsTools: true, inputPricePer1k: 0.00125, outputPricePer1k: 0.01, premium: true, enabled: false },
  // NOTE (verified 2026-12-02 against the live model list): there is no
  // `gemini-3.8-flash` — that id was removed from the registry. The
  // free-tier fallback is `gemini-2.5-flash` above (see GEMINI_FALLBACK_MODEL
  // in free-tier.ts). Gemini generation on this key currently returns 402
  // (prepayment credits depleted), so the gateway treats 402 as a
  // failover-eligible error and falls through to OpenRouter.
];

export class GeminiAdapter implements IAiProvider {
  readonly name = 'gemini';

  isConfigured(): boolean {
    return Boolean(process.env[ENV_VAR] ?? process.env[ENV_VAR_ALIAS]);
  }

  private apiKey(): string {
    const key = process.env[ENV_VAR] ?? process.env[ENV_VAR_ALIAS];
    if (!key) throw new ProviderKeyMissingError(this.name, ENV_VAR);
    return key;
  }

  async listModels(): Promise<AiModelInfo[]> {
    // Returns the full catalogue INCLUDING enabled:false models: the
    // app's picker filters on `enabled` (contract, fix round 2 item
    // 5b) instead of the server silently dropping dead models from
    // the list. Routing (selectRoute) and supportsModel() below still
    // refuse disabled models, so listing them can never start a chat
    // on one.
    return GEMINI_MODELS.map((m) => ({ ...m }));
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
      // Same empty-delta rule as CompatibleAdapter: chunks with no text,
      // no tool calls and no usage are skipped so the stream never
      // floods the client with empty non-done frames. Only the final
      // done chunk may be empty.
      if (!done && text === '' && toolCalls.length === 0 && !usage) continue;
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
