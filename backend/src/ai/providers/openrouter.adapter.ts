/**
 * BlablaX — OpenRouter adapter (free tier, emergency fallback only).
 *
 * OpenRouter also exposes an OpenAI-compatible API, so this adapter is
 * a thin configuration over CompatibleAdapter.
 *
 * Configuration (backend env only, never in a client):
 *   OPENROUTER_API_KEY — free OpenRouter API key from
 *                        https://openrouter.ai (no card required for
 *                        the free tier, per research 2026-12-01).
 *
 * The emergency model `openrouter/free` is OpenRouter's free-model
 * auto-router: it routes to whichever free model is available. Its
 * free-tier limit is small (50 requests/day at strict $0, per research
 * 2026-12-01 — verify live), so it is the LAST link in the free-tier
 * chain (see free-tier.ts), never the primary. Because the model is
 * chosen by OpenRouter, its capabilities (tools, vision, context)
 * vary; the gateway advertises it conservatively (tools on, vision
 * off) and the caller must not depend on a specific model here.
 */
import { CompatibleAdapter } from './compatible.adapter';
import type { AiModelInfo } from './provider.interface';

export const OPENROUTER_BASE_URL = 'https://openrouter.ai/api/v1';
export const OPENROUTER_API_KEY_ENV_VAR = 'OPENROUTER_API_KEY';

export const OPENROUTER_MODELS: AiModelInfo[] = [
  {
    id: 'openrouter/free',
    provider: 'openrouter',
    displayName: 'OpenRouter Free (auto-routed)',
    contextWindow: 32_768,
    maxOutputTokens: 4096,
    supportsStreaming: true,
    supportsVision: false,
    supportsTools: true,
    inputPricePer1k: 0,
    outputPricePer1k: 0,
    premium: false,
    enabled: true,
  },
];

export class OpenRouterAdapter extends CompatibleAdapter {
  constructor() {
    super({
      name: 'openrouter',
      baseUrl: OPENROUTER_BASE_URL,
      apiKeyEnvVar: OPENROUTER_API_KEY_ENV_VAR,
      models: OPENROUTER_MODELS.map((m) => m.id),
    });
  }

  protected override modelInfo(id: string): AiModelInfo {
    const known = OPENROUTER_MODELS.find((m) => m.id === id);
    if (known) return { ...known };
    return super.modelInfo(id);
  }
}
