/**
 * BlablaX — Subscription plans (Phase 5–8).
 *
 * Plan definitions are QUOTA DIMENSIONS ONLY. There are deliberately NO
 * prices, billing amounts, currencies, or payment details here — pricing
 * lives in the billing system (Stripe), never hardcoded in the backend.
 * A plan is just a name + the token quotas the AI gateway enforces.
 *
 * Plans: free, plus, pro, business, enterprise. `0` means unlimited for
 * that dimension. Unknown plan names resolve to `free` (fail-closed).
 *
 * The user's plan is stored on the user record (`users.plan`, migration
 * 001_init.sql; `UserRepository.setPlan`) and loaded per request by the
 * AI auth guard — the gateway never falls back to a hardcoded plan when
 * a real user record exists.
 */
import type { QuotaPolicy } from '../ai/usage.service';

export type PlanName = 'free' | 'plus' | 'pro' | 'business' | 'enterprise';

export const PLAN_NAMES: PlanName[] = ['free', 'plus', 'pro', 'business', 'enterprise'];

export function isPlanName(value: unknown): value is PlanName {
  return typeof value === 'string' && (PLAN_NAMES as string[]).includes(value);
}

/** Quota dimensions per plan. No prices — see the header comment. */
export const PLANS: Record<PlanName, QuotaPolicy> = {
  free: { plan: 'free', dailyTokenLimit: 50_000, monthlyTokenLimit: 500_000, maxTokensPerRequest: 4096 },
  plus: { plan: 'plus', dailyTokenLimit: 500_000, monthlyTokenLimit: 5_000_000, maxTokensPerRequest: 8192 },
  pro: { plan: 'pro', dailyTokenLimit: 2_000_000, monthlyTokenLimit: 20_000_000, maxTokensPerRequest: 16_384 },
  business: { plan: 'business', dailyTokenLimit: 10_000_000, monthlyTokenLimit: 100_000_000, maxTokensPerRequest: 32_768 },
  enterprise: { plan: 'enterprise', dailyTokenLimit: 0, monthlyTokenLimit: 0, maxTokensPerRequest: 0 },
};

/** Resolve a plan name to its quota policy; unknown/missing names → free. */
export function quotaPolicyForPlan(plan?: string | null): QuotaPolicy {
  if (plan && isPlanName(plan)) return PLANS[plan];
  return PLANS.free;
}
