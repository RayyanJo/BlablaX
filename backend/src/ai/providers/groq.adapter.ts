/**
 * BlablaX — Groq adapter (free tier, primary).
 *
 * Groq exposes an OpenAI-compatible API, so this adapter is a thin
 * configuration over CompatibleAdapter — no duplicated HTTP/SSE logic.
 *
 * Configuration (backend env only, never in a client):
 *   GROQ_API_KEY — free Groq API key from https://console.groq.com
 *                  (no card required for the free tier, per research
 *                  2026-12-01; verify current terms in AI Studio /
 *                  the Groq console before relying on them).
 *
 * Free-tier limits (research, 2026-12-01 — verify live in the Groq
 * console; limits are org-level and may change):
 *   30 requests/min, 1,000 requests/day, 8,000 tokens/min,
 *   200,000 tokens/day per model. The gateway's 429-failover chain
 *   (see free-tier.ts) is what keeps a burst from failing the user.
 *
 * Models (free tier, per research 2026-12-01):
 *   openai/gpt-oss-120b — primary. Reasoning + tool calling, 128k ctx.
 *   qwen/qwen3.8-27b    — Arabic-heavy chats. Strong Arabic support.
 * Prices are 0: the free tier is unpriced; token usage is still
 * tracked (for quota accounting) but never billed.
 */
import { CompatibleAdapter } from './compatible.adapter';
import type { AiModelInfo } from './provider.interface';

export const GROQ_BASE_URL = 'https://api.groq.com/openai/v1';
export const GROQ_API_KEY_ENV_VAR = 'GROQ_API_KEY';

export const GROQ_MODELS: AiModelInfo[] = [
  {
    id: 'openai/gpt-oss-120b',
    provider: 'groq',
    displayName: 'GPT-OSS 120B (Groq)',
    contextWindow: 131_072,
    maxOutputTokens: 8192,
    supportsStreaming: true,
    supportsVision: false,
    supportsTools: true,
    inputPricePer1k: 0,
    outputPricePer1k: 0,
    premium: false,
    enabled: true,
  },
  {
    id: 'openai/gpt-oss-20b',
    provider: 'groq',
    displayName: 'GPT-OSS 20B (Groq)',
    contextWindow: 131_072,
    maxOutputTokens: 8192,
    supportsStreaming: true,
    supportsVision: false,
    supportsTools: true,
    inputPricePer1k: 0,
    outputPricePer1k: 0,
    premium: false,
    enabled: true,
  },
  {
    id: 'qwen/qwen3.8-27b',
    provider: 'groq',
    displayName: 'Qwen3.8 27B (Groq, Arabic)',
    contextWindow: 131_072,
    maxOutputTokens: 8192,
    supportsStreaming: true,
    supportsVision: false,
    supportsTools: true,
    inputPricePer1k: 0,
    outputPricePer1k: 0,
    premium: false,
    enabled: true,
  },
];

export class GroqAdapter extends CompatibleAdapter {
  constructor() {
    super({
      name: 'groq',
      baseUrl: GROQ_BASE_URL,
      apiKeyEnvVar: GROQ_API_KEY_ENV_VAR,
      models: GROQ_MODELS.map((m) => m.id),
    });
  }

  protected override modelInfo(id: string): AiModelInfo {
    const known = GROQ_MODELS.find((m) => m.id === id);
    if (known) return { ...known };
    return super.modelInfo(id);
  }
}
