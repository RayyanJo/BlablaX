/**
 * BlablaX — PlanService (Phase 5–8).
 *
 * Resolves a user's actual plan from the users repository (via
 * UsersService) and maps it to the quota policy the AI gateway enforces.
 * The gateway must never enforce a hardcoded default when a real user
 * record exists — callers pass the plan resolved here.
 */
import { Injectable } from '@nestjs/common';
import { UsersService } from '../users/users.service';
import { PLANS, PlanName, isPlanName, quotaPolicyForPlan } from './plans';
import type { QuotaPolicy } from '../ai/usage.service';

@Injectable()
export class PlanService {
  constructor(private readonly users: UsersService) {}

  /** The user's stored plan, or 'free' when the user has none / is unknown. */
  async getPlanForUser(userId: string): Promise<PlanName> {
    const user = await this.users.findById(userId);
    return isPlanName(user?.plan) ? user.plan : 'free';
  }

  /** Quota policy for a user, resolved from their stored plan. */
  async quotaForUser(userId: string): Promise<QuotaPolicy> {
    return quotaPolicyForPlan(await this.getPlanForUser(userId));
  }

  /** Quota policy for a plan name (unknown names → free). */
  quotaForPlan(plan?: string | null): QuotaPolicy {
    return quotaPolicyForPlan(plan);
  }

  listPlans(): Array<{ name: PlanName; quota: QuotaPolicy }> {
    return (Object.keys(PLANS) as PlanName[]).map((name) => ({ name, quota: PLANS[name] }));
  }
}
