/**
 * BlablaX — Free-tier AI routing (zero budget).
 *
 * Pure logic (no NestJS / I/O) so it is unit-testable in isolation.
 * The NestJS gateway (`ai-gateway.service.ts`) wraps this module and
 * adds providers, rate limiting and usage recording.
 *
 * Design (research, 2026-12-01 — verify live limits in each provider
 * console before relying on them; free tiers change):
 *
 *   Chain (default):  Groq gpt-oss-120b  →  Gemini 3.8 Flash  →  OpenRouter free
 *   Chain (Arabic):   Groq qwen3.8-27b   →  Groq gpt-oss-120b →  Gemini 3.8 Flash → OpenRouter free
 *
 *   - Groq is primary: free, no card, OpenAI-compatible, reasoning +
 *     tool calling. 30 RPM / 1,000 RPD / 8,000 TPM / 200,000 TPD.
 *   - Gemini is the fallback reserve: smartest of the three, 1M
 *     context, multimodal — but its free quota is scarce and Google
 *     no longer publishes a fixed table, so it is never the primary.
 *   - OpenRouter free is the emergency last link only (50/day at $0).
 *   - No free tier safely carries a production chat app alone. The
 *     chain + per-user daily caps + 429-fallback is what makes the
 *     zero-budget design workable at small scale.
 *
 * Rules enforced by the gateway (not here):
 *   - A provider with no key configured is skipped, never faked.
 *   - A missing key (ProviderKeyMissingError) skips to the next link.
 *   - 429 / 402 / 5xx / network errors fail over; 401 / 400 fail fast.
 *   - A provider that fails repeatedly is circuit-broken (skipped
 *     for a cooldown) instead of being hammered on every request.
 *   - History is truncated to a prompt-token budget before the call
 *     so long conversations cannot blow the free quotas in one go.
 */
import type { AiMessage } from './providers/provider.interface';
import { estimateTokens } from './providers/provider.interface';

export interface FreeTierCandidate {
  provider: string;
  model: string;
}

/** Primary free model (Groq). Reasoning + tool calling, 128k context. */
export const GROQ_PRIMARY_MODEL = 'openai/gpt-oss-120b';
/** Arabic-heavy chats (Groq). Strong Arabic support. */
export const GROQ_ARABIC_MODEL = 'qwen/qwen3.8-27b';
/** Fallback reserve (Gemini). Smartest, 1M context, scarce free quota. */
export const GEMINI_FALLBACK_MODEL = 'gemini-2.5-flash';
/** Emergency last link (OpenRouter free auto-router). */
export const OPENROUTER_EMERGENCY_MODEL = 'openrouter/free';

/**
 * Default free-tier model when the caller passes none (fix round 2,
 * item 5a): qwen (the Arabic chain start) for Arabic-heavy chats,
 * gpt-oss-120b otherwise. The non-Arabic default is unchanged; the
 * Arabic default is the chain's first link, so the request and the
 * chain agree instead of the request naming gpt-oss while the chain
 * starts on qwen.
 */
export function defaultFreeTierModel(arabicHeavy: boolean): string {
  return arabicHeavy ? GROQ_ARABIC_MODEL : GROQ_PRIMARY_MODEL;
}

export const FREE_TIER_CHAIN_DEFAULT: FreeTierCandidate[] = [
  { provider: 'groq', model: GROQ_PRIMARY_MODEL },
  { provider: 'gemini', model: GEMINI_FALLBACK_MODEL },
  { provider: 'openrouter', model: OPENROUTER_EMERGENCY_MODEL },
];

export const FREE_TIER_CHAIN_ARABIC: FreeTierCandidate[] = [
  { provider: 'groq', model: GROQ_ARABIC_MODEL },
  { provider: 'groq', model: GROQ_PRIMARY_MODEL },
  { provider: 'gemini', model: GEMINI_FALLBACK_MODEL },
  { provider: 'openrouter', model: OPENROUTER_EMERGENCY_MODEL },
];

/** Env var holding each free-tier provider's key (backend only). */
export const FREE_TIER_ENV_VARS: Record<string, string> = {
  groq: 'GROQ_API_KEY',
  gemini: 'GEMINI_API_KEY',
  openrouter: 'OPENROUTER_API_KEY',
};

/**
 * Research-derived provider daily request limits (2026-12-01).
 * These are ORG-level provider limits, not per-user limits — the
 * gateway's per-user cap (below) is what protects them. Gemini's
 * 20/day is the least certain number here (trackers, not a published
 * table) and is deliberately conservative.
 */
export const FREE_TIER_PROVIDER_DAILY_REQUEST_LIMITS: Record<string, number> = {
  groq: 1000,
  gemini: 20,
  openrouter: 50,
};

/** Default per-user free-tier requests/day (env AI_FREE_TIER_DAILY_REQUESTS). */
export const FREE_TIER_USER_DAILY_REQUESTS_DEFAULT = 50;

/** Default prompt-token budget for free-tier history truncation (env AI_FREE_TIER_MAX_PROMPT_TOKENS). */
export const FREE_TIER_MAX_PROMPT_TOKENS_DEFAULT = 8000;

export function freeTierDailyRequestLimit(): number {
  const raw = Number(process.env.AI_FREE_TIER_DAILY_REQUESTS ?? FREE_TIER_USER_DAILY_REQUESTS_DEFAULT);
  return Number.isFinite(raw) && raw > 0 ? Math.floor(raw) : FREE_TIER_USER_DAILY_REQUESTS_DEFAULT;
}

export function freeTierMaxPromptTokens(): number {
  const raw = Number(process.env.AI_FREE_TIER_MAX_PROMPT_TOKENS ?? FREE_TIER_MAX_PROMPT_TOKENS_DEFAULT);
  return Number.isFinite(raw) && raw > 0 ? Math.floor(raw) : FREE_TIER_MAX_PROMPT_TOKENS_DEFAULT;
}

/** Providers whose free-tier key is currently configured (env presence only — never logs a key). */
export function configuredFreeTierProviders(env: NodeJS.ProcessEnv = process.env): string[] {
  return Object.entries(FREE_TIER_ENV_VARS)
    .filter(([provider, envVar]) => {
      if (provider === 'gemini') return Boolean(env[envVar] ?? env.GOOGLE_GEMINI_API_KEY);
      return Boolean(env[envVar]);
    })
    .map(([provider]) => provider);
}

const ARABIC_RE = /[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\uFB50-\uFDFF\uFE70-\uFEFF]/g;
const LATIN_RE = /[A-Za-z]/g;

/**
 * True when the conversation is Arabic-heavy: at least 3 Arabic-script
 * characters and Arabic is more than 30% of the letter content.
 * Used only to pick the chain (Arabic-first vs default); the user can
 * override it per request.
 */
export function isArabicHeavy(messages: AiMessage[]): boolean {
  const text = messages.map((m) => m.content).join('\n');
  const arabic = (text.match(ARABIC_RE) ?? []).length;
  const latin = (text.match(LATIN_RE) ?? []).length;
  if (arabic < 3) return false;
  return arabic / (arabic + latin) > 0.3;
}

/**
 * Truncate history to a prompt-token budget, newest-first.
 * System messages are always kept; the most recent user/assistant
 * turns are kept within budget; the last user message is always kept
 * even if it alone exceeds the budget (a request must never be sent
 * with no user message). Returns a new array, oldest-first.
 */
export function truncateHistory(messages: AiMessage[], maxPromptTokens: number): AiMessage[] {
  if (messages.length === 0) return [];
  const cost = (m: AiMessage) => estimateTokens(m.content) + 4;
  const system = messages.filter((m) => m.role === 'system');
  const rest = messages.filter((m) => m.role !== 'system');
  const systemCost = system.reduce((s, m) => s + cost(m), 0);
  let budget = Math.max(0, maxPromptTokens - systemCost);
  const kept: AiMessage[] = [];
  for (let i = rest.length - 1; i >= 0; i--) {
    const m = rest[i];
    const c = cost(m);
    if (kept.length > 0 && c > budget) continue; // skip older turns that no longer fit
    if (i === rest.length - 1) {
      // Last message is always kept, even over budget.
      kept.unshift(m);
      budget -= c;
    } else if (c <= budget) {
      kept.unshift(m);
      budget -= c;
    }
  }
  return [...system, ...kept];
}

export interface FreeTierChainOptions {
  arabicHeavy?: boolean;
  /** Explicit starting model (must be a free-tier model); chain starts there. */
  startModel?: string;
  /** Providers with a key configured; unconfigured providers are dropped. */
  configuredProviders: string[];
}

/** Resolve the ordered free-tier chain for a request. Empty = nothing is configured. */
export function resolveFreeTierChain(opts: FreeTierChainOptions): FreeTierCandidate[] {
  const base = opts.arabicHeavy ? FREE_TIER_CHAIN_ARABIC : FREE_TIER_CHAIN_DEFAULT;
  let chain = [...base];
  if (opts.startModel) {
    const idx = chain.findIndex((c) => c.model === opts.startModel);
    if (idx >= 0) chain = chain.slice(idx);
    // Unknown start model: ignore it — never fail a request over a typo,
    // and never silently serve a model the caller did not ask for outside
    // the free-tier chain. The full chain is used instead.
  }
  const seen = new Set<string>();
  return chain.filter((c) => {
    if (!opts.configuredProviders.includes(c.provider)) return false;
    const key = `${c.provider}:${c.model}`;
    if (seen.has(key)) return false;
    seen.add(key);
    return true;
  });
}

/**
 * Per-user daily request cap (in-memory, single instance).
 * Counts completed free-tier chat calls per user per UTC day.
 * Production MUST back this with Postgres/Redis so it survives
 * restarts and is consistent across instances — the interface is
 * deliberately tiny so that swap is mechanical.
 */
export class DailyRequestCap {
  private readonly counts = new Map<string, number>();

  private dayKey(userId: string, now: Date): string {
    return `${userId}:${now.toISOString().slice(0, 10)}`;
  }

  check(userId: string, limit: number, now: Date = new Date()): { allowed: boolean; remaining: number; used: number } {
    const used = this.counts.get(this.dayKey(userId, now)) ?? 0;
    return { allowed: used < limit, remaining: Math.max(0, limit - used), used };
  }

  record(userId: string, now: Date = new Date()): void {
    const key = this.dayKey(userId, now);
    this.counts.set(key, (this.counts.get(key) ?? 0) + 1);
  }
}

/**
 * Per-provider circuit breaker (in-memory, single instance).
 * Opens after `failureThreshold` consecutive failures and stays open
 * for `cooldownMs`; while open the provider is skipped entirely.
 * A success closes it immediately. `nowMs` is injectable for tests.
 */
export class CircuitBreaker {
  private readonly failures = new Map<string, number>();
  private readonly openedAt = new Map<string, number>();

  constructor(
    private readonly failureThreshold = 3,
    private readonly cooldownMs = 60_000,
  ) {}

  canTry(provider: string, nowMs: number = Date.now()): boolean {
    const opened = this.openedAt.get(provider);
    if (opened === undefined) return true;
    if (nowMs - opened >= this.cooldownMs) {
      this.openedAt.delete(provider);
      this.failures.set(provider, 0);
      return true;
    }
    return false;
  }

  recordSuccess(provider: string): void {
    this.failures.set(provider, 0);
    this.openedAt.delete(provider);
  }

  recordFailure(provider: string, nowMs: number = Date.now()): void {
    const count = (this.failures.get(provider) ?? 0) + 1;
    this.failures.set(provider, count);
    if (count >= this.failureThreshold) this.openedAt.set(provider, nowMs);
  }

  isOpen(provider: string, nowMs: number = Date.now()): boolean {
    return !this.canTry(provider, nowMs);
  }
}
