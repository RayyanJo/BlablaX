/**
 * Quota enforcement spec (Phase 5–8): the gateway enforces the caller's
 * ACTUAL plan, resolved from the users repository — never a hardcoded
 * default. Plan definitions live in src/subscriptions/plans.ts and
 * contain quota dimensions only (no prices).
 */
import { Test } from '@nestjs/testing';
import { ConfigModule } from '@nestjs/config';
import configuration from '../config/configuration';
import { AiGatewayService, QuotaExceededError } from './ai-gateway.service';
import { UsageService, InMemoryUsageStore } from './usage.service';
import { ProviderKeyMissingError } from './providers/provider.interface';
import { PLANS, PLAN_NAMES, quotaPolicyForPlan } from '../subscriptions/plans';
import { PlanService } from '../subscriptions/plan.service';
import { UsersModule } from '../users/users.module';
import { UsersService } from '../users/users.service';
import type { AiModelInfo } from './providers/provider.interface';

const MODEL: AiModelInfo = {
  id: 'gpt-4o-mini', provider: 'openai', displayName: 'GPT-4o mini', contextWindow: 128_000,
  maxOutputTokens: 4096, supportsStreaming: true, supportsVision: false, supportsTools: true,
  inputPricePer1k: 0.00015, outputPricePer1k: 0.0006, premium: false, enabled: true,
};

describe('Plan definitions', () => {
  it('defines all five plans with quota dimensions and NO prices', () => {
    expect(PLAN_NAMES).toEqual(['free', 'plus', 'pro', 'business', 'enterprise']);
    for (const name of PLAN_NAMES) {
      const policy = PLANS[name];
      expect(policy.plan).toBe(name);
      expect(typeof policy.dailyTokenLimit).toBe('number');
      expect(typeof policy.monthlyTokenLimit).toBe('number');
      expect(typeof policy.maxTokensPerRequest).toBe('number');
      // No price anywhere in the plan definition.
      expect(JSON.stringify(policy)).not.toMatch(/price|cost|usd|\$/i);
    }
  });

  it('resolves unknown plan names to free (fail-closed)', () => {
    expect(quotaPolicyForPlan('nope').plan).toBe('free');
    expect(quotaPolicyForPlan(undefined).plan).toBe('free');
    expect(quotaPolicyForPlan('pro').plan).toBe('pro');
  });
});

describe('PlanService (plan loaded from the users repository)', () => {
  let plans: PlanService;
  let users: UsersService;

  beforeEach(async () => {
    const m = await Test.createTestingModule({
      imports: [ConfigModule.forRoot({ isGlobal: true, load: [configuration] }), UsersModule],
      providers: [PlanService],
    }).compile();
    plans = m.get(PlanService);
    users = m.get(UsersService);
  });

  it('returns the user stored plan, and free for unknown users', async () => {
    const u = await users.create({ email: 'plan@blablax.test', displayName: 'Plan', passwordHash: 'x' });
    expect(await plans.getPlanForUser(u.id)).toBe('free');
    await users.setPlan(u.id, 'pro');
    expect(await plans.getPlanForUser(u.id)).toBe('pro');
    expect((await plans.quotaForUser(u.id)).dailyTokenLimit).toBe(PLANS.pro.dailyTokenLimit);
    expect(await plans.getPlanForUser('no-such-user')).toBe('free');
  });

  it('rejects unknown plan names when setting a plan', async () => {
    const u = await users.create({ email: 'plan2@blablax.test', displayName: 'Plan2', passwordHash: 'x' });
    await expect(users.setPlan(u.id, 'diamond')).rejects.toThrow(/Unknown plan/);
  });
});

describe('AiGatewayService quota enforcement (actual plan)', () => {
  let gateway: AiGatewayService;
  let usage: UsageService;

  beforeEach(async () => {
    const m = await Test.createTestingModule({
      providers: [
        AiGatewayService,
        { provide: UsageService, useFactory: () => new UsageService(new InMemoryUsageStore()) },
      ],
    }).compile();
    gateway = m.get(AiGatewayService);
    usage = m.get(UsageService);
  });

  it('throws QuotaExceededError when the free-plan daily quota is exhausted', async () => {
    await usage.recordUsage({ userId: 'u-free', provider: 'openai', model: MODEL, usage: { promptTokens: 49_000, completionTokens: 1000, totalTokens: 50_000 } });
    await expect(
      gateway.chat({ model: 'gpt-4o-mini', messages: [{ role: 'user', content: 'hi' }] }, { userId: 'u-free', plan: 'free' }),
    ).rejects.toThrow(QuotaExceededError);
  });

  it('does NOT quota-block an enterprise user with the same usage (fails at the provider instead)', async () => {
    await usage.recordUsage({ userId: 'u-ent', provider: 'openai', model: MODEL, usage: { promptTokens: 49_000, completionTokens: 1000, totalTokens: 50_000 } });
    // Enterprise limits are 0 = unlimited, so quota passes; with no
    // provider key the gateway fails honestly with ProviderKeyMissingError.
    await expect(
      gateway.chat({ model: 'gpt-4o-mini', messages: [{ role: 'user', content: 'hi' }] }, { userId: 'u-ent', plan: 'enterprise' }),
    ).rejects.toThrow(ProviderKeyMissingError);
  });

  it('enforces the per-request limit of the caller plan', async () => {
    const big = 'x'.repeat(100_000);
    await expect(
      gateway.chat({ model: 'gpt-4o-mini', messages: [{ role: 'user', content: big }] }, { userId: 'u-free', plan: 'free' }),
    ).rejects.toThrow(QuotaExceededError);
    // The same request fits the Pro per-request limit (16,384)? No — the
    // 100k-char prompt is ~25k tokens, still over Pro's limit, so it is
    // refused too; the point is the refusal names the caller's plan.
    await expect(
      gateway.chat({ model: 'gpt-4o-mini', messages: [{ role: 'user', content: big }] }, { userId: 'u-pro', plan: 'pro' }),
    ).rejects.toThrow(/plan "pro"/);
  });
});
