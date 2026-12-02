/**
 * BlablaX — Ollama adapter (self-hosted open models, local only).
 *
 * Ollama exposes an OpenAI-compatible API at `/v1`, so this adapter
 * is a thin configuration over CompatibleAdapter — no duplicated
 * HTTP/SSE logic.
 *
 * Configuration (backend env only):
 *   OLLAMA_BASE_URL — default http://localhost:11434 (override with
 *                     OLLAMA_BASE_URL when Ollama runs elsewhere).
 *   No API key: local Ollama needs no auth. The adapter sends the
 *   literal bearer value 'ollama' (a placeholder, NOT a credential)
 *   because the shared HTTP code always sets an Authorization header.
 *
 * Hardware (research 2026-12-01 — verify on your machine):
 *   qwen3:8b  ~5 GB RAM · qwen3:14b ~9 GB RAM · gpt-oss:120b needs
 *   far more (tens of GB) and is NOT a laptop model. Local models
 *   are for DEV / PRIVACY (one user at a time on CPU), NOT for
 *   multi-user free hosting — a free CPU tier cannot serve them to
 *   many users. Set OLLAMA_BASE_URL only when a local Ollama server
 *   is actually running; otherwise the adapter reports unhealthy
 *   and the gateway skips it (never fakes a reply).
 *
 * Ollama tags move — verify each tag in the Ollama library before
 * pulling (`ollama pull <tag>`). The catalogue below is the
 * registry in `open-source-models.ts`, restricted to Ollama access.
 */
import { CompatibleAdapter } from './compatible.adapter';
import type { AiModelInfo } from './provider.interface';
import { openModelsForAccess } from '../open-source-models';

export const OLLAMA_BASE_URL_ENV_VAR = 'OLLAMA_BASE_URL';
export const OLLAMA_DEFAULT_BASE_URL = 'http://localhost:11434';

export const OLLAMA_MODELS: AiModelInfo[] = openModelsForAccess('ollama').map((m) => ({
  id: m.id,
  provider: 'ollama',
  displayName: `${m.displayName} (Ollama, local)`,
  contextWindow: m.contextWindow,
  maxOutputTokens: 4096,
  supportsStreaming: true,
  supportsVision: m.supportsVision,
  supportsTools: m.supportsTools,
  inputPricePer1k: 0,
  outputPricePer1k: 0,
  premium: false,
  enabled: true,
}));

export class OllamaAdapter extends CompatibleAdapter {
  constructor() {
    super({
      name: 'ollama',
      baseUrl: process.env[OLLAMA_BASE_URL_ENV_VAR] ?? OLLAMA_DEFAULT_BASE_URL,
      requiresApiKey: false,
      models: OLLAMA_MODELS.map((m) => m.id),
    });
  }

  override isConfigured(): boolean {
    // Only an explicitly set OLLAMA_BASE_URL counts as configured:
    // the http://localhost:11434 default is not a real deployment
    // (there is no Ollama server on the Render host).
    return Boolean(process.env[OLLAMA_BASE_URL_ENV_VAR]);
  }

  protected override modelInfo(id: string): AiModelInfo {
    const known = OLLAMA_MODELS.find((m) => m.id === id);
    if (known) return { ...known };
    return super.modelInfo(id);
  }
}
