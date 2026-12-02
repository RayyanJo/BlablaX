/**
 * BlablaX — Open-source / open-weight model registry.
 *
 * Pure data (no I/O, no NestJS) so it is unit-testable and reusable by
 * docs and the admin UI. This registry is the single place that records
 * WHICH open models BlablaX knows about, under WHAT licence, and HOW
 * each one is reached. It does NOT download weights and does NOT claim
 * any live call works — every entry is marked `verifiedLive: false`
 * until a real call with a real key / local server succeeds.
 *
 * GitHub vs Hugging Face — do not confuse them:
 *   - GitHub hosts the CODE and tools (Ollama, llama.cpp, LM Studio,
 *     vLLM, the model authors' repos). You get the software there.
 *   - Hugging Face Hub hosts the MODEL WEIGHTS (2.4M+ models). You
 *     download weights from there (or let Ollama pull them for you).
 *   - Hugging Face Inference Providers NO LONGER gives free credits:
 *     as of autumn 2026 a free account gets HTTP 402 and must buy
 *     credits. It is listed here ONLY as a weight-download source
 *     for self-hosting, NEVER as a free hosted API.
 *
 * Licences are recorded from the model cards / research (2026-12-01);
 * re-check the licence on the model's Hugging Face page before
 * commercial use — licences change and some "open" models carry
 * use restrictions.
 */

export type OpenModelAccess =
  | 'groq' // hosted free tier (Groq)
  | 'openrouter-free' // OpenRouter :free auto-router / free models, where listed
  | 'ollama' // self-hosted via Ollama (local hardware)
  | 'compatible'; // any OpenAI-compatible host that offers it

export interface OpenSourceModel {
  /** Canonical id as used by the provider that serves it. */
  id: string;
  /** Family / display name. */
  displayName: string;
  /** Licence, as stated on the model card. */
  licence: string;
  /** How BlablaX can reach it. */
  access: OpenModelAccess[];
  /** Max context window in tokens (0 = varies by host / unknown). */
  contextWindow: number;
  supportsTools: boolean;
  supportsVision: boolean;
  /** What it is best for in BlablaX. */
  bestFor: string;
  /** Ollama tag to pull, when self-hosting (verify in the Ollama library — tags move). */
  ollamaTag?: string;
  /** True only after a real call with a real key / local server succeeded. */
  verifiedLive: boolean;
  notes?: string;
}

export const OPEN_SOURCE_MODELS: OpenSourceModel[] = [
  {
    id: 'openai/gpt-oss-120b',
    displayName: 'GPT-OSS 120B',
    licence: 'Apache 2.0',
    access: ['groq', 'ollama'],
    contextWindow: 131_072,
    supportsTools: true,
    supportsVision: false,
    bestFor: 'Primary free model: reasoning + tool calling + agents.',
    ollamaTag: 'gpt-oss:120b',
    verifiedLive: false,
    notes: 'Free-tier primary in the gateway chain (see free-tier.ts).',
  },
  {
    id: 'openai/gpt-oss-20b',
    displayName: 'GPT-OSS 20B',
    licence: 'Apache 2.0',
    access: ['groq', 'ollama'],
    contextWindow: 131_072,
    supportsTools: true,
    supportsVision: false,
    bestFor: 'Lighter reasoning model: faster / cheaper Groq calls, smaller local runs.',
    ollamaTag: 'gpt-oss:20b',
    verifiedLive: false,
  },
  {
    id: 'qwen/qwen3.8-27b',
    displayName: 'Qwen3.8 27B',
    licence: 'Apache 2.0',
    access: ['groq', 'ollama'],
    contextWindow: 131_072,
    supportsTools: true,
    supportsVision: false,
    bestFor: 'Arabic-heavy chats: strongest Arabic of the open models.',
    ollamaTag: 'qwen3:14b',
    verifiedLive: false,
    notes: 'Qwen3 is the strongest open family for Arabic (29 native languages). Locally, qwen3:8b (~5 GB RAM) or qwen3:14b (~9 GB RAM) are the practical sizes; the 27B Groq id is the hosted form.',
  },
  {
    id: 'qwen3:8b',
    displayName: 'Qwen3 8B (local)',
    licence: 'Apache 2.0',
    access: ['ollama'],
    contextWindow: 40_960,
    supportsTools: true,
    supportsVision: false,
    bestFor: 'Local dev / privacy: runs on 8 GB RAM.',
    ollamaTag: 'qwen3:8b',
    verifiedLive: false,
  },
  {
    id: 'qwen3:14b',
    displayName: 'Qwen3 14B (local)',
    licence: 'Apache 2.0',
    access: ['ollama'],
    contextWindow: 40_960,
    supportsTools: true,
    supportsVision: false,
    bestFor: 'Local dev / privacy: better Arabic than 8B, needs ~9 GB RAM.',
    ollamaTag: 'qwen3:14b',
    verifiedLive: false,
  },
  {
    id: 'deepseek-v4',
    displayName: 'DeepSeek V4',
    licence: 'MIT',
    access: ['openrouter-free', 'compatible'],
    contextWindow: 0,
    supportsTools: true,
    supportsVision: false,
    bestFor: 'Frontier open reasoning, where a compatible host offers it.',
    verifiedLive: false,
    notes: 'Reached via OpenRouter free / compatible providers WHERE AVAILABLE — check openrouter.ai/models for the current :free id before use; ids rotate and were not verified live here.',
  },
  {
    id: 'deepseek-v4.1-flash',
    displayName: 'DeepSeek V4.1 Flash',
    licence: 'MIT',
    access: ['openrouter-free', 'compatible'],
    contextWindow: 0,
    supportsTools: true,
    supportsVision: false,
    bestFor: 'Fast frontier open model, where a compatible host offers it.',
    verifiedLive: false,
    notes: 'Same caveat as DeepSeek V4: check the host catalogue for the current free id.',
  },
  {
    id: 'gemma3:12b',
    displayName: 'Gemma 3 12B (local)',
    licence: 'Gemma licence (Google)',
    access: ['ollama', 'openrouter-free'],
    contextWindow: 131_072,
    supportsTools: true,
    supportsVision: true,
    bestFor: 'Laptop-friendly multimodal model (128k context).',
    ollamaTag: 'gemma3:12b',
    verifiedLive: false,
  },
  {
    id: 'gemma3:27b',
    displayName: 'Gemma 3 27B (local)',
    licence: 'Gemma licence (Google)',
    access: ['ollama', 'openrouter-free'],
    contextWindow: 131_072,
    supportsTools: true,
    supportsVision: true,
    bestFor: 'Stronger multimodal model; needs substantially more RAM than 12B.',
    ollamaTag: 'gemma3:27b',
    verifiedLive: false,
  },
  {
    id: 'mistral-small3.1',
    displayName: 'Mistral Small 3.1',
    licence: 'Apache 2.0',
    access: ['ollama', 'compatible'],
    contextWindow: 131_072,
    supportsTools: true,
    supportsVision: true,
    bestFor: 'Multimodal 128k model for general chat + images.',
    ollamaTag: 'mistral-small3.1',
    verifiedLive: false,
    notes: 'Verify the exact Ollama tag in the Ollama library before pulling.',
  },
  {
    id: 'devstral',
    displayName: 'Devstral',
    licence: 'Apache 2.0',
    access: ['ollama', 'compatible'],
    contextWindow: 131_072,
    supportsTools: true,
    supportsVision: false,
    bestFor: 'Coding agent: code generation, review and repo work.',
    ollamaTag: 'devstral',
    verifiedLive: false,
    notes: 'Agent/coding option — wire it as an agent model, not the default chat model.',
  },
  {
    id: 'phi4-mini',
    displayName: 'Phi-4-mini (3.8B)',
    licence: 'MIT',
    access: ['ollama'],
    contextWindow: 131_072,
    supportsTools: true,
    supportsVision: false,
    bestFor: 'Light local option: low-resource devices, quick answers.',
    ollamaTag: 'phi4-mini',
    verifiedLive: false,
  },
  {
    id: 'glm-5.3-flash',
    displayName: 'GLM-5.3 Flash',
    licence: 'MIT',
    access: ['compatible'],
    contextWindow: 0,
    supportsTools: true,
    supportsVision: false,
    bestFor: 'Frontier open option where a compatible host offers it.',
    verifiedLive: false,
    notes: 'No Ollama tag recorded — use only where a compatible host lists it.',
  },
];

/** Models reachable through a given access route. */
export function openModelsForAccess(access: OpenModelAccess): OpenSourceModel[] {
  return OPEN_SOURCE_MODELS.filter((m) => m.access.includes(access));
}

/** Find a registry entry by id (any access route). */
export function findOpenModel(id: string): OpenSourceModel | undefined {
  return OPEN_SOURCE_MODELS.find((m) => m.id === id);
}
