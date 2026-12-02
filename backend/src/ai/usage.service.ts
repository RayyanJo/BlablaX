/**
 * BlablaX — AI Gateway: token / quota usage tracking.
 *
 * Two layers:
 *  1. `QuotaTracker` — pure, in-memory quota logic (unit-testable).
 *     A request first reserves an *estimated* token budget, then the
 *     real provider-reported usage reconciles the reservation.
 *  2. `UsageStore` — persistence interface. The in-memory implementation
 *     is for development / single-instance use only. Production MUST use
 *     the Postgres implementation (table `ai_usage`, migration owned by
 *     the database module) so usage survives restarts and is consistent
 *     across instances. In-memory usage is lost on restart — documented
 *     limitation, never presented as durable billing data.
 *
 * Billing invariant: only provider-reported token counts are billed.
 * Estimates are for quota pre-checks only.
 */
import { TokenUsage, estimateTokens, AiMessage } from './providers/provider.interface';
import { estimateCostUsd } from './model-registry';
import type { AiModelInfo } from './providers/provider.interface';
import { PLANS } from '../subscriptions/plans';

export interface UsageRecord {
  id: string;
  userId: string;
  /** Null for agent-initiated calls (agentId set instead). */
  agentId?: string | null;
  conversationId?: string | null;
  provider: string;
  model: string;
  promptTokens: number;
  completionTokens: number;
  totalTokens: number;
  estimatedCostUsd: number;
  requestId?: string;
  createdAt: Date;
}

export interface UsageStore {
  record(record: Omit<UsageRecord, 'id' | 'createdAt'>): Promise<UsageRecord>;
  /** Total tokens (and cost) for a user in a window. */
  sumForUser(userId: string, from: Date, to: Date): Promise<{ totalTokens: number; estimatedCostUsd: number; requestCount: number }>;
  sumForAgent(agentId: string, from: Date, to: Date): Promise<{ totalTokens: number; estimatedCostUsd: number; requestCount: number }>;
  /** Totals across ALL users in a window (admin reporting). */
  sumAll(from: Date, to: Date): Promise<{ totalTokens: number; estimatedCostUsd: number; requestCount: number }>;
  /** All records, in insertion order (admin reporting; in-memory only). */
  listAll(): Promise<UsageRecord[]>;
}

/** Development-only store. Data is lost on restart. */
export class InMemoryUsageStore implements UsageStore {
  private readonly records: UsageRecord[] = [];

  async record(record: Omit<UsageRecord, 'id' | 'createdAt'>): Promise<UsageRecord> {
    const saved: UsageRecord = {
      ...record,
      id: `usage_${Date.now()}_${Math.random().toString(36).slice(2, 8)}`,
      createdAt: new Date(),
    };
    this.records.push(saved);
    return saved;
  }

  async sumForUser(userId: string, from: Date, to: Date) {
    return this.sum(this.records.filter((r) => r.userId === userId && r.createdAt >= from && r.createdAt <= to));
  }

  async sumForAgent(agentId: string, from: Date, to: Date) {
    return this.sum(this.records.filter((r) => r.agentId === agentId && r.createdAt >= from && r.createdAt <= to));
  }

  async sumAll(from: Date, to: Date) {
    return this.sum(this.records.filter((r) => r.createdAt >= from && r.createdAt <= to));
  }

  async listAll(): Promise<UsageRecord[]> {
    return [...this.records];
  }

  private sum(rows: UsageRecord[]) {
    return {
      totalTokens: rows.reduce((s, r) => s + r.totalTokens, 0),
      estimatedCostUsd: rows.reduce((s, r) => s + r.estimatedCostUsd, 0),
      requestCount: rows.length,
    };
  }
}

export interface QuotaPolicy {
  /** Max tokens per user per calendar day (0 = unlimited). */
  dailyTokenLimit: number;
  /** Max tokens per user per calendar month (0 = unlimited). */
  monthlyTokenLimit: number;
  /** Max tokens in a single request (0 = model limit applies). */
  maxTokensPerRequest: number;
  /** Plan name this policy belongs to (free / plus / pro / business / enterprise). */
  plan: string;
}

/**
 * Plan quota policies, defined once in `src/subscriptions/plans.ts`
 * (quota dimensions only — no prices). Re-exported here so existing
 * imports keep working; do not fork the values.
 */
export const DEFAULT_QUOTA_POLICIES: Record<string, QuotaPolicy> = PLANS;

export interface QuotaCheck {
  allowed: boolean;
  reason?: string;
  /** Tokens remaining in the tightest applicable window (Infinity when unlimited). */
  remainingDaily: number;
  remainingMonthly: number;
  /** Estimated tokens this request would consume (prompt estimate + maxTokens). */
  estimatedTokens: number;
}

/**
 * Pure quota logic. `usedToday` / `usedThisMonth` are supplied by the
 * caller (from UsageStore) so this class stays testable without a DB.
 */
export class QuotaTracker {
  check(
    policy: QuotaPolicy,
    messages: AiMessage[],
    maxTokens: number | undefined,
    usedToday: number,
    usedThisMonth: number,
  ): QuotaCheck {
    const promptEstimate = messages.reduce((s, m) => s + estimateTokens(m.content) + 4, 0);
    const completionEstimate = maxTokens ?? 1024;
    const estimatedTokens = promptEstimate + completionEstimate;

    if (policy.maxTokensPerRequest > 0 && estimatedTokens > policy.maxTokensPerRequest) {
      return {
        allowed: false,
        reason: `Request exceeds the per-request limit of ${policy.maxTokensPerRequest} tokens for plan "${policy.plan}".`,
        remainingDaily: Math.max(0, policy.dailyTokenLimit - usedToday),
        remainingMonthly: Math.max(0, policy.monthlyTokenLimit - usedThisMonth),
        estimatedTokens,
      };
    }
    if (policy.dailyTokenLimit > 0 && usedToday + estimatedTokens > policy.dailyTokenLimit) {
      return {
        allowed: false,
        reason: `Daily token quota exceeded for plan "${policy.plan}" (${usedToday.toLocaleString()} used, limit ${policy.dailyTokenLimit.toLocaleString()}).`,
        remainingDaily: Math.max(0, policy.dailyTokenLimit - usedToday),
        remainingMonthly: Math.max(0, policy.monthlyTokenLimit - usedThisMonth),
        estimatedTokens,
      };
    }
    if (policy.monthlyTokenLimit > 0 && usedThisMonth + estimatedTokens > policy.monthlyTokenLimit) {
      return {
        allowed: false,
        reason: `Monthly token quota exceeded for plan "${policy.plan}".`,
        remainingDaily: Math.max(0, policy.dailyTokenLimit - usedToday),
        remainingMonthly: Math.max(0, policy.monthlyTokenLimit - usedThisMonth),
        estimatedTokens,
      };
    }
    return {
      allowed: true,
      remainingDaily: policy.dailyTokenLimit > 0 ? policy.dailyTokenLimit - usedToday : Number.POSITIVE_INFINITY,
      remainingMonthly: policy.monthlyTokenLimit > 0 ? policy.monthlyTokenLimit - usedThisMonth : Number.POSITIVE_INFINITY,
      estimatedTokens,
    };
  }
}

/** NestJS-facing service: records real usage and exposes quota checks. */
export class UsageService {
  private readonly tracker = new QuotaTracker();

  constructor(
    private readonly store: UsageStore = new InMemoryUsageStore(),
    private readonly metrics?: { recordAiCall(): void },
  ) {}

  async recordUsage(input: {
    userId: string;
    agentId?: string | null;
    conversationId?: string | null;
    provider: string;
    model: AiModelInfo;
    usage: TokenUsage;
    requestId?: string;
  }): Promise<UsageRecord> {
    this.metrics?.recordAiCall();
    return this.store.record({
      userId: input.userId,
      agentId: input.agentId ?? null,
      conversationId: input.conversationId ?? null,
      provider: input.provider,
      model: input.model.id,
      promptTokens: input.usage.promptTokens,
      completionTokens: input.usage.completionTokens,
      totalTokens: input.usage.totalTokens,
      estimatedCostUsd: estimateCostUsd(input.model, input.usage.promptTokens, input.usage.completionTokens),
      requestId: input.requestId,
    });
  }

  async checkQuota(
    policy: QuotaPolicy,
    userId: string,
    messages: AiMessage[],
    maxTokens?: number,
  ): Promise<QuotaCheck> {
    const now = new Date();
    const startOfDay = new Date(now.getFullYear(), now.getMonth(), now.getDate());
    const startOfMonth = new Date(now.getFullYear(), now.getMonth(), 1);
    const [today, month] = await Promise.all([
      this.store.sumForUser(userId, startOfDay, now),
      this.store.sumForUser(userId, startOfMonth, now),
    ]);
    return this.tracker.check(policy, messages, maxTokens, today.totalTokens, month.totalTokens);
  }

  async getUsageSummary(userId: string, days = 30) {
    const to = new Date();
    const from = new Date(to.getTime() - days * 24 * 60 * 60 * 1000);
    return this.store.sumForUser(userId, from, to);
  }

  /** Admin reporting: totals across all users for the current calendar month. */
  async getTotalUsageThisMonth() {
    const now = new Date();
    const startOfMonth = new Date(now.getFullYear(), now.getMonth(), 1);
    return this.store.sumAll(startOfMonth, now);
  }

  /** Admin reporting: all recorded usage entries (in-memory store only). */
  async listUsage(): Promise<UsageRecord[]> {
    return this.store.listAll();
  }
}
