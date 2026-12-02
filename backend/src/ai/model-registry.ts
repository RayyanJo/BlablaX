/**
 * BlablaX — AI Gateway: model registry, routing and failover selection.
 *
 * Pure logic (no NestJS / I/O) so it is unit-testable in isolation.
 * The NestJS service (`ai-gateway.service.ts`) wraps this registry and
 * adds providers, rate limiting and usage recording.
 *
 * Routing policy (admin-configurable, stored in DB in production):
 *  - A model id maps to a primary provider and an ordered failover list.
 *  - `selectRoute` returns the ordered candidate list for a request.
 *  - `nextFailoverCandidate` advances after a retryable failure.
 *  - Failover NEVER retries non-retryable errors (401/400) on the same
 *    provider, and never sends a request to a provider the admin has
 *    disabled or that does not support the requested model.
 *  - Premium models are only routed for users/plans allowed to use them
 *    (checked by the gateway service, not here — this module is plan-agnostic).
 */
import { AiModelInfo, IAiProvider } from './providers/provider.interface';

export interface ModelRoute {
  /** Canonical model id the user asked for. */
  modelId: string;
  /** Ordered providers to try: [primary, ...failovers]. */
  providers: string[];
  /** Optional per-model overrides (temperature cap, max tokens). */
  maxTokens?: number;
}

export interface RoutingContext {
  modelId: string;
  /** Providers the admin has enabled for this deployment. */
  enabledProviders: string[];
  /** Provider -> models it currently serves (from adapter listModels). */
  providerModels: Map<string, AiModelInfo[]>;
  /** Explicit admin routes; fall back to "any enabled provider that serves the model". */
  routes?: ModelRoute[];
}

export interface RouteCandidate {
  provider: string;
  model: AiModelInfo;
  /** 0 = primary, >0 = failover depth. */
  failoverDepth: number;
}

/**
 * Resolve the ordered candidate list for a chat request.
 * Throws when no enabled provider can serve the model — the gateway
 * turns this into a clean 503 / 400, never a silent fallback to a
 * different model the user did not ask for.
 */
export function selectRoute(ctx: RoutingContext): RouteCandidate[] {
  const explicit = ctx.routes?.find((r) => r.modelId === ctx.modelId);
  const orderedProviders: string[] = explicit
    ? explicit.providers
    : [...ctx.enabledProviders];

  const candidates: RouteCandidate[] = [];
  for (const providerName of orderedProviders) {
    if (!ctx.enabledProviders.includes(providerName)) continue;
    const models = ctx.providerModels.get(providerName) ?? [];
    const model = models.find((m) => m.id === ctx.modelId && m.enabled);
    if (!model) continue;
    // De-duplicate: same model served by two providers is two candidates,
    // but the same provider must not appear twice.
    if (candidates.some((c) => c.provider === providerName)) continue;
    candidates.push({ provider: providerName, model, failoverDepth: candidates.length });
  }
  if (candidates.length === 0) {
    throw new Error(
      `No enabled provider can serve model "${ctx.modelId}". ` +
        `Check the model registry and provider configuration.`,
    );
  }
  return candidates;
}

/** Advance to the next failover candidate after a retryable failure, or null when exhausted. */
export function nextFailoverCandidate(
  candidates: RouteCandidate[],
  failedIndex: number,
): RouteCandidate | null {
  return candidates[failedIndex + 1] ?? null;
}

/** A failure is failover-eligible only for retryable provider errors. */
export function isFailoverEligible(error: unknown): boolean {
  if (error && typeof error === 'object' && 'retryable' in error) {
    return (error as { retryable: boolean }).retryable === true;
  }
  // Network / timeout errors (no HTTP status) are retryable.
  if (error instanceof Error && /abort|timed?\s?out|ECONN|ENOTFOUND|fetch failed/i.test(error.message)) {
    return true;
  }
  return false;
}

/** Cost estimate in USD for a request, from registry prices. Billing uses real usage, not this. */
export function estimateCostUsd(model: AiModelInfo, promptTokens: number, completionTokens: number): number {
  return (promptTokens / 1000) * model.inputPricePer1k + (completionTokens / 1000) * model.outputPricePer1k;
}

/** Default registry: built from the adapters' static catalogues. */
export function buildDefaultRoutes(
  adapters: IAiProvider[],
  catalogues: Map<string, AiModelInfo[]>,
): ModelRoute[] {
  const routes: ModelRoute[] = [];
  for (const [provider, models] of catalogues) {
    for (const model of models) {
      if (!model.enabled) continue;
      const existing = routes.find((r) => r.modelId === model.id);
      if (existing) {
        // Same model id on a second provider = automatic failover candidate.
        if (!existing.providers.includes(provider)) existing.providers.push(provider);
      } else {
        routes.push({ modelId: model.id, providers: [provider] });
      }
    }
  }
  void adapters;
  return routes;
}
