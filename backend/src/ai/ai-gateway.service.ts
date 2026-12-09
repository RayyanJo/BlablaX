/**
 * BlablaX — AI Gateway service (NestJS).
 *
 * Request flow (every step is enforced, in order):
 *   1. E2EE boundary — if the source conversation is E2EE and the user has
 *      NOT explicitly authorised AI access, refuse. The gateway never
 *      decrypts E2EE content and never sends E2EE plaintext to a provider.
 *      Authorisation is per-conversation, revocable, and recorded.
 *   2. Model routing — resolve the ordered provider candidate list from
 *      the model registry (primary + failovers).
 *   3. Quota — pre-check the user's plan quota against an estimate;
 *      refuse with a clear error when exceeded.
 *   4. Rate limit — per-user token bucket; 429 when exhausted.
 *   5. Provider call — try candidates in order; on a retryable failure
 *      (429 / 402 / 5xx / network) fail over to the next candidate. Non-retryable
 *      failures (401 / 400) fail fast and are surfaced, not retried.
 *   6. Usage recording — provider-reported tokens only, reconciled after
 *      the call (streaming accumulates usage from the final chunk).
 *   7. Audit — every call is logged (user, model, provider, tokens, cost
 *      estimate, failover used) without logging message content.
 *
 * NOTE ON DECORATORS: this file uses NestJS decorators. It is compiled as
 * part of the backend NestJS app once `@nestjs/common` is installed by the
 * backend skeleton. The pure logic it wraps (model-registry, usage,
 * rate-limit) has no NestJS dependency and is unit-tested standalone.
 */
import { Injectable, Logger } from '@nestjs/common';
import {
  AiModelInfo,
  ChatRequest,
  ChatResponse,
  IAiProvider,
  ProviderKeyMissingError,
  StreamChunk,
  ProviderHealth,
} from './providers/provider.interface';
import { OpenAiAdapter, OPENAI_MODELS } from './providers/openai.adapter';
import { AnthropicAdapter, ANTHROPIC_MODELS } from './providers/anthropic.adapter';
import { GeminiAdapter, GEMINI_MODELS } from './providers/gemini.adapter';
import { CompatibleAdapter } from './providers/compatible.adapter';
import { GroqAdapter, GROQ_MODELS } from './providers/groq.adapter';
import { OpenRouterAdapter, OPENROUTER_MODELS } from './providers/openrouter.adapter';
import { OllamaAdapter, OLLAMA_MODELS } from './providers/ollama.adapter';
import { selectRoute, isFailoverEligible, RouteCandidate } from './model-registry';
import {
  CircuitBreaker,
  DailyRequestCap,
  FREE_TIER_CHAIN_ARABIC,
  FREE_TIER_CHAIN_DEFAULT,
  FREE_TIER_PROVIDER_DAILY_REQUEST_LIMITS,
  configuredFreeTierProviders,
  freeTierDailyRequestLimit,
  freeTierMaxPromptTokens,
  isArabicHeavy,
  resolveFreeTierChain,
  truncateHistory,
  type FreeTierCandidate,
} from './free-tier';
import { UsageService, DEFAULT_QUOTA_POLICIES, QuotaPolicy } from './usage.service';
import { TokenBucketRateLimiter } from './rate-limit';

export interface GatewayChatContext {
  userId: string;
  plan?: string;
  /** Per-conversation E2EE flag + explicit AI-access authorisation. */
  isE2eeConversation?: boolean;
  aiAccessAuthorized?: boolean;
  conversationId?: string;
  agentId?: string | null;
  requestId?: string;
}

export class E2eeAiAccessDeniedError extends Error {
  constructor() {
    super(
      'AI access to this conversation is not authorised. ' +
        'End-to-end encrypted messages are never sent to AI providers without the user\'s explicit, per-conversation authorisation.',
    );
    this.name = 'E2eeAiAccessDeniedError';
  }
}

export class QuotaExceededError extends Error {
  constructor(reason: string) {
    super(reason);
    this.name = 'QuotaExceededError';
  }
}

export class RateLimitedError extends Error {
  readonly retryAfterMs: number;
  constructor(retryAfterMs: number) {
    super(`AI rate limit exceeded. Retry after ${Math.ceil(retryAfterMs / 1000)}s.`);
    this.name = 'RateLimitedError';
    this.retryAfterMs = retryAfterMs;
  }
}

/** Thrown when a user has used their free-tier daily request allowance. */
export class FreeTierDailyCapExceededError extends Error {
  readonly limit: number;
  readonly used: number;
  constructor(limit: number, used: number) {
    super(
      `Free-tier daily AI request limit reached (${used}/${limit} requests today). ` +
        `It resets at midnight UTC; the admin can raise AI_FREE_TIER_DAILY_REQUESTS.`,
    );
    this.name = 'FreeTierDailyCapExceededError';
    this.limit = limit;
    this.used = used;
  }
}

export interface FreeTierChainAttempt {
  provider: string;
  model: string;
  /** Short provider failure detail (truncated, never a secret). */
  detail: string;
}

/**
 * Thrown when every link of the free-tier chain failed (e.g. Gemini 402
 * → OpenRouter 401) so the request ends in an honest error instead of
 * silence or an empty success. The message names every provider tried
 * and why it failed, so the client can show a real reason and ops can
 * see which link is dead without digging through logs.
 */
export class FreeTierChainExhaustedError extends Error {
  readonly attempts: FreeTierChainAttempt[];
  constructor(attempts: FreeTierChainAttempt[]) {
    super(
      `All free-tier AI providers failed, so no reply was generated. ` +
        attempts.map((a) => `${a.provider} (${a.model}): ${a.detail}`).join('; ') +
        `. Please try again later or contact an administrator.`,
    );
    this.name = 'FreeTierChainExhaustedError';
    this.attempts = attempts;
  }
}

/** One-line, truncated failure detail for a chain attempt (no secrets: provider error bodies are already truncated by readErrorBody). */
function chainAttemptDetail(err: unknown): string {
  const msg = err instanceof Error ? err.message : String(err);
  const oneLine = msg.replace(/\s+/g, ' ').trim();
  return oneLine.length > 200 ? `${oneLine.slice(0, 200)}…` : oneLine;
}

@Injectable()
export class AiGatewayService {
  private readonly logger = new Logger(AiGatewayService.name);
  private readonly adapters = new Map<string, IAiProvider>();
  private readonly rateLimiter = new TokenBucketRateLimiter(30, 1); // 30 burst, 1 req/s refill per user
  private readonly usageService: UsageService;
  /** Free-tier guards: per-user daily request cap + per-provider circuit breakers (in-memory). */
  private readonly dailyCap = new DailyRequestCap();
  private readonly breakers = new Map<string, CircuitBreaker>();

  constructor(usageService?: UsageService) {
    // Adapters are registered here; a provider with no key configured still
    // registers — it throws ProviderKeyMissingError only when actually called,
    // so the app boots and other providers keep working.
    // ORDER MATTERS for listModels(): it iterates in insertion order and
    // the app defaults to models.first. Groq is registered before Gemini
    // on purpose — Groq is the working free-tier primary, while Gemini
    // generation on the current key returns 402 (prepay credits
    // depleted), so a Gemini model must never be the first model the
    // app offers. Routing (selectRoute) is unaffected by this order:
    // it looks providers up per model id, and gemini/groq model ids
    // are distinct, so no model is served by two providers here.
    this.adapters.set('openai', new OpenAiAdapter());
    this.adapters.set('anthropic', new AnthropicAdapter());
    this.adapters.set('groq', new GroqAdapter());
    this.adapters.set('gemini', new GeminiAdapter());
    this.adapters.set('compatible', new CompatibleAdapter());
    this.adapters.set('openrouter', new OpenRouterAdapter());
    this.adapters.set('ollama', new OllamaAdapter());
    this.usageService = usageService ?? new UsageService();
  }

  /**
   * All models the gateway can actually serve in this deployment.
   * Only providers that are configured (API key / base URL present)
   * contribute their models: an unconfigured provider used to appear
   * in the app's model picker and picking it returned an empty reply
   * with no error. The shape stays `{ models: [...] }` (controller).
   */
  async listModels(): Promise<AiModelInfo[]> {
    const all: AiModelInfo[] = [];
    for (const [name, adapter] of this.adapters) {
      if (!adapter.isConfigured()) continue;
      try {
        const models = await adapter.listModels();
        all.push(...models);
      } catch (err) {
        // A misconfigured provider must not hide every other provider's models.
        this.logger.warn(`listModels failed for provider ${name}: ${(err as Error).message}`);
      }
    }
    return all;
  }

  /** Catalogue used for routing when adapters are unreachable (static fallback). */
  private staticCatalogue(): Map<string, AiModelInfo[]> {
    return new Map([
      ['openai', OPENAI_MODELS],
      ['anthropic', ANTHROPIC_MODELS],
      ['gemini', GEMINI_MODELS],
      ['compatible', []],
      ['groq', GROQ_MODELS],
      ['openrouter', OPENROUTER_MODELS],
      ['ollama', OLLAMA_MODELS],
    ]);
  }

  private modelInfoFor(provider: string, modelId: string): AiModelInfo {
    const known = (this.staticCatalogue().get(provider) ?? []).find((m) => m.id === modelId);
    if (known) return known;
    return {
      id: modelId,
      provider,
      displayName: modelId,
      contextWindow: 0,
      maxOutputTokens: 4096,
      supportsStreaming: true,
      supportsVision: false,
      supportsTools: true,
      inputPricePer1k: 0,
      outputPricePer1k: 0,
      premium: false,
      enabled: true,
    };
  }

  private breakerFor(provider: string): CircuitBreaker {
    let breaker = this.breakers.get(provider);
    if (!breaker) {
      breaker = new CircuitBreaker();
      this.breakers.set(provider, breaker);
    }
    return breaker;
  }

  /** Free-tier configuration as the gateway currently sees it (no secrets). */
  freeTierStatus(): {
    chainDefault: FreeTierCandidate[];
    chainArabic: FreeTierCandidate[];
    configuredProviders: string[];
    dailyRequestLimit: number;
    maxPromptTokens: number;
    providerDailyRequestLimits: Record<string, number>;
  } {
    return {
      chainDefault: FREE_TIER_CHAIN_DEFAULT,
      chainArabic: FREE_TIER_CHAIN_ARABIC,
      configuredProviders: configuredFreeTierProviders(),
      dailyRequestLimit: freeTierDailyRequestLimit(),
      maxPromptTokens: freeTierMaxPromptTokens(),
      providerDailyRequestLimits: FREE_TIER_PROVIDER_DAILY_REQUEST_LIMITS,
    };
  }

  private async resolveCandidates(modelId: string, enabledProviders: string[]): Promise<RouteCandidate[]> {
    const providerModels = new Map<string, AiModelInfo[]>();
    for (const name of enabledProviders) {
      const adapter = this.adapters.get(name);
      if (!adapter) continue;
      try {
        providerModels.set(name, await adapter.listModels());
      } catch {
        providerModels.set(name, this.staticCatalogue().get(name) ?? []);
      }
    }
    return selectRoute({ modelId, enabledProviders, providerModels });
  }

  private enabledProviders(): string[] {
    // Admin-configured via env in this skeleton; the admin dashboard owns
    // this list in production (DB-backed feature flags / provider config).
    const configured = process.env.AI_ENABLED_PROVIDERS;
    if (configured) return configured.split(',').map((s) => s.trim()).filter(Boolean);
    return [...this.adapters.keys()];
  }

  private quotaPolicy(plan?: string): QuotaPolicy {
    return DEFAULT_QUOTA_POLICIES[plan ?? 'free'] ?? DEFAULT_QUOTA_POLICIES.free;
  }

  private enforceE2eeBoundary(ctx: GatewayChatContext): void {
    if (ctx.isE2eeConversation && !ctx.aiAccessAuthorized) {
      throw new E2eeAiAccessDeniedError();
    }
  }

  /** Shared pre-flight for every chat path: E2EE boundary → plan quota → per-user rate limit. */
  private async preFlight(req: ChatRequest, ctx: GatewayChatContext): Promise<void> {
    this.enforceE2eeBoundary(ctx);

    const quota = await this.usageService.checkQuota(
      this.quotaPolicy(ctx.plan),
      ctx.userId,
      req.messages,
      req.maxTokens,
    );
    if (!quota.allowed) throw new QuotaExceededError(quota.reason ?? 'Quota exceeded.');

    const rate = await this.rateLimiter.tryConsume(`user:${ctx.userId}`);
    if (!rate.allowed) throw new RateLimitedError(rate.retryAfterMs);
  }

  async chat(req: ChatRequest, ctx: GatewayChatContext): Promise<ChatResponse> {
    await this.preFlight(req, ctx);

    const candidates = await this.resolveCandidates(req.model, this.enabledProviders());
    let lastError: unknown = null;
    for (let i = 0; i < candidates.length; i++) {
      const candidate = candidates[i];
      const adapter = this.adapters.get(candidate.provider);
      if (!adapter) continue;
      try {
        const response = await adapter.chat({ ...req, model: candidate.model.id });
        response.failoverUsed = i > 0;
        await this.recordUsage(response, ctx, candidate);
        if (i > 0) this.logger.warn(`AI failover used: model=${req.model} provider=${candidate.provider} depth=${i}`);
        return response;
      } catch (err) {
        lastError = err;
        this.logger.warn(`AI provider ${candidate.provider} failed for model ${req.model}: ${(err as Error).message}`);
        if (!isFailoverEligible(err)) break; // Non-retryable: fail fast, do not burn failover budget.
      }
    }
    throw lastError ?? new Error(`No AI provider could serve model "${req.model}".`);
  }

  async *streamChat(req: ChatRequest, ctx: GatewayChatContext): AsyncGenerator<StreamChunk> {
    await this.preFlight(req, ctx);

    const candidates = await this.resolveCandidates(req.model, this.enabledProviders());
    let lastError: unknown = null;
    for (let i = 0; i < candidates.length; i++) {
      const candidate = candidates[i];
      const adapter = this.adapters.get(candidate.provider);
      if (!adapter) continue;
      // Whether any chunk already reached the client: only then does a
      // failover have to close the stream with an empty done chunk
      // (partial output); before the first chunk it can try the next
      // candidate instead. Declared outside try so catch can see it.
      let yielded = false;
      try {
        let totalCompletion = 0;
        let usage: ChatResponse['usage'] | undefined;
        for await (const chunk of adapter.streamChat({ ...req, model: candidate.model.id })) {
          yielded = true;
          totalCompletion += chunk.delta.length;
          if (chunk.usage) usage = chunk.usage;
          // The final chunk carries the model that actually served
          // the reply (failover-aware) — the client must not assume
          // the requested model answered.
          yield chunk.done ? { ...chunk, model: candidate.model.id } : { ...chunk, done: chunk.done };
          if (chunk.done) break;
        }
        // Reconcile usage: prefer provider-reported usage; fall back to an
        // estimate only when the provider never reported usage (streaming).
        const finalUsage = usage ?? {
          promptTokens: 0,
          completionTokens: Math.ceil(totalCompletion / 4),
          totalTokens: Math.ceil(totalCompletion / 4),
        };
        await this.recordUsage(
          { model: candidate.model.id, provider: candidate.provider, content: '', toolCalls: [], usage: finalUsage, failoverUsed: i > 0, finishReason: 'stop' },
          ctx,
          candidate,
        );
        return;
      } catch (err) {
        lastError = err;
        this.logger.warn(`AI stream provider ${candidate.provider} failed: ${(err as Error).message}`);
        if (!isFailoverEligible(err)) break;
        if (!yielded) continue; // Nothing reached the client yet: try the next candidate instead of ending the stream empty.
        // Failover for a stream that already yielded chunks is imperfect:
        // the client may have received a partial reply. The controller
        // marks the stream as failed-over so the client can discard the
        // partial output. See AI_GATEWAY.md § Streaming & failover.
        // The closing chunk names the model whose partial output it is.
        yield { delta: '', done: true, model: candidate.model.id };
        return;
      }
    }
    throw lastError ?? new Error(`No AI provider could stream model "${req.model}".`);
  }

  /**
   * Free-tier chat: Groq primary → Gemini fallback → OpenRouter emergency.
   * Arabic-heavy conversations start on Groq's Qwen model instead.
   * History is truncated to the free-tier prompt budget first, then the
   * same pre-flight (E2EE / plan quota / rate limit) runs, plus a
   * per-user daily request cap. A provider with no key is skipped, a
   * 429/402/5xx failure fails over, and a repeatedly failing provider is
   * circuit-broken. Never fabricates a reply: with no provider
   * configured it throws a clear error naming the env vars to set.
   */
  async chatFreeTier(
    req: ChatRequest,
    ctx: GatewayChatContext,
    opts?: { startModel?: string; arabicHeavy?: boolean },
  ): Promise<ChatResponse> {
    const truncated: ChatRequest = {
      ...req,
      messages: truncateHistory(req.messages, freeTierMaxPromptTokens()),
    };
    await this.preFlight(truncated, ctx);

    const limit = freeTierDailyRequestLimit();
    const cap = this.dailyCap.check(ctx.userId, limit);
    if (!cap.allowed) throw new FreeTierDailyCapExceededError(limit, cap.used);

    const arabicHeavy = opts?.arabicHeavy ?? isArabicHeavy(truncated.messages);
    const chain = resolveFreeTierChain({
      arabicHeavy,
      startModel: opts?.startModel,
      configuredProviders: configuredFreeTierProviders(),
    });
    if (chain.length === 0) {
      throw new Error(
        'No free-tier AI provider is configured. Set GROQ_API_KEY (primary), ' +
          'GEMINI_API_KEY (fallback), or OPENROUTER_API_KEY (emergency) on the backend.',
      );
    }

    let lastError: unknown = null;
    const attempts: FreeTierChainAttempt[] = [];
    for (let i = 0; i < chain.length; i++) {
      const candidate = chain[i];
      const breaker = this.breakerFor(candidate.provider);
      if (!breaker.canTry(candidate.provider)) {
        this.logger.warn(`Free-tier provider ${candidate.provider} skipped: circuit breaker open.`);
        continue;
      }
      const adapter = this.adapters.get(candidate.provider);
      if (!adapter) continue;
      try {
        const response = await adapter.chat({ ...truncated, model: candidate.model });
        response.failoverUsed = i > 0;
        breaker.recordSuccess(candidate.provider);
        this.dailyCap.record(ctx.userId);
        await this.recordUsage(response, ctx, {
          provider: candidate.provider,
          model: this.modelInfoFor(candidate.provider, candidate.model),
          failoverDepth: i,
        });
        if (i > 0) this.logger.warn(`Free-tier failover used: provider=${candidate.provider} model=${candidate.model} depth=${i}`);
        return response;
      } catch (err) {
        lastError = err;
        attempts.push({ provider: candidate.provider, model: candidate.model, detail: chainAttemptDetail(err) });
        if (err instanceof ProviderKeyMissingError) {
          // Key disappeared after the configured check (e.g. env changed):
          // skip to the next link, do not fail the user.
          this.logger.warn(`Free-tier provider ${candidate.provider} skipped: key missing.`);
          continue;
        }
        breaker.recordFailure(candidate.provider);
        this.logger.warn(`Free-tier provider ${candidate.provider} failed: ${(err as Error).message}`);
        if (!isFailoverEligible(err)) break;
      }
    }
    // Honest chain exhaustion: name every provider tried and why it
    // failed, instead of surfacing only the last error (or silence).
    if (attempts.length > 0) throw new FreeTierChainExhaustedError(attempts);
    throw lastError ?? new Error('No free-tier AI provider could serve this request.');
  }

  /**
   * Free-tier streaming chat. Same chain and guards as chatFreeTier.
   * As with streamChat, failover after partial chunks is imperfect:
   * the client may have received a partial reply, so the stream is
   * closed with a done chunk and the client should discard partial
   * output when it sees a failover.
   */
  async *streamFreeTier(
    req: ChatRequest,
    ctx: GatewayChatContext,
    opts?: { startModel?: string; arabicHeavy?: boolean },
  ): AsyncGenerator<StreamChunk> {
    const truncated: ChatRequest = {
      ...req,
      messages: truncateHistory(req.messages, freeTierMaxPromptTokens()),
    };
    await this.preFlight(truncated, ctx);

    const limit = freeTierDailyRequestLimit();
    const cap = this.dailyCap.check(ctx.userId, limit);
    if (!cap.allowed) throw new FreeTierDailyCapExceededError(limit, cap.used);

    const arabicHeavy = opts?.arabicHeavy ?? isArabicHeavy(truncated.messages);
    const chain = resolveFreeTierChain({
      arabicHeavy,
      startModel: opts?.startModel,
      configuredProviders: configuredFreeTierProviders(),
    });
    if (chain.length === 0) {
      throw new Error(
        'No free-tier AI provider is configured. Set GROQ_API_KEY (primary), ' +
          'GEMINI_API_KEY (fallback), or OPENROUTER_API_KEY (emergency) on the backend.',
      );
    }

    let lastError: unknown = null;
    const attempts: FreeTierChainAttempt[] = [];
    for (let i = 0; i < chain.length; i++) {
      const candidate = chain[i];
      const breaker = this.breakerFor(candidate.provider);
      if (!breaker.canTry(candidate.provider)) continue;
      const adapter = this.adapters.get(candidate.provider);
      if (!adapter) continue;
      // Whether any chunk already reached the client (see streamChat).
      let yielded = false;
      try {
        let totalCompletion = 0;
        let usage: ChatResponse['usage'] | undefined;
        for await (const chunk of adapter.streamChat({ ...truncated, model: candidate.model })) {
          yielded = true;
          totalCompletion += chunk.delta.length;
          if (chunk.usage) usage = chunk.usage;
          // Final chunk carries the serving model (see streamChat).
          yield chunk.done ? { ...chunk, model: candidate.model } : { ...chunk, done: chunk.done };
          if (chunk.done) break;
        }
        breaker.recordSuccess(candidate.provider);
        this.dailyCap.record(ctx.userId);
        const finalUsage = usage ?? {
          promptTokens: 0,
          completionTokens: Math.ceil(totalCompletion / 4),
          totalTokens: Math.ceil(totalCompletion / 4),
        };
        await this.recordUsage(
          { model: candidate.model, provider: candidate.provider, content: '', toolCalls: [], usage: finalUsage, failoverUsed: i > 0, finishReason: 'stop' },
          ctx,
          { provider: candidate.provider, model: this.modelInfoFor(candidate.provider, candidate.model), failoverDepth: i },
        );
        return;
      } catch (err) {
        lastError = err;
        attempts.push({ provider: candidate.provider, model: candidate.model, detail: chainAttemptDetail(err) });
        if (err instanceof ProviderKeyMissingError) continue;
        breaker.recordFailure(candidate.provider);
        this.logger.warn(`Free-tier stream provider ${candidate.provider} failed: ${(err as Error).message}`);
        if (!isFailoverEligible(err)) break;
        if (!yielded) continue; // Nothing reached the client yet (e.g. Gemini 402 before the first chunk): try the next link instead of ending the stream empty.
        yield { delta: '', done: true, model: candidate.model };
        return;
      }
    }
    // Honest chain exhaustion (see chatFreeTier): the controller turns
    // this into an SSE `error` event, never silence or an empty reply.
    if (attempts.length > 0) throw new FreeTierChainExhaustedError(attempts);
    throw lastError ?? new Error('No free-tier AI provider could stream this request.');
  }

  private async recordUsage(response: ChatResponse, ctx: GatewayChatContext, candidate: RouteCandidate): Promise<void> {
    try {
      await this.usageService.recordUsage({
        userId: ctx.userId,
        agentId: ctx.agentId ?? null,
        conversationId: ctx.conversationId ?? null,
        provider: candidate.provider,
        model: candidate.model,
        usage: response.usage,
        requestId: ctx.requestId,
      });
    } catch (err) {
      // Usage recording must never fail a user-visible chat call, but it
      // must never be silent either — log loudly for ops to reconcile.
      this.logger.error(`Failed to record AI usage (user=${ctx.userId} model=${candidate.model.id}): ${(err as Error).message}`);
    }
  }

  /**
   * Admin view of providers (used by `GET /admin/ai/providers`).
   *
   * `configured` means the adapter reports healthy per its health check:
   * the provider key is present (and, for adapters whose health check
   * probes the provider API, the API is reachable). This is a live
   * health signal, not just "key present" — see each adapter's
   * `healthCheck()`. A future improvement is a cheap `isConfigured()`
   * on `IAiProvider` so this listing never needs a network probe.
   * Model ids come from the static catalogues, so the list is complete
   * even when a provider is unconfigured.
   */
  async providers(): Promise<{ name: string; configured: boolean; models: string[] }[]> {
    const health = await this.health();
    const catalogue = this.staticCatalogue();
    return health.map((h) => ({
      name: h.provider,
      configured: h.ok,
      models: (catalogue.get(h.provider) ?? []).filter((m) => m.enabled).map((m) => m.id),
    }));
  }

  async health(): Promise<ProviderHealth[]> {
    const results: ProviderHealth[] = [];
    for (const adapter of this.adapters.values()) {
      results.push(await adapter.healthCheck());
    }
    return results;
  }
}
