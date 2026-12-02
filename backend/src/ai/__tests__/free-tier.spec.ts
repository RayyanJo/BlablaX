/**
 * BlablaX — Free-tier routing unit tests (Jest).
 *
 * No provider keys are used and no live provider call is made: the
 * env vars are cleared in `beforeEach`, so every free-tier attempt
 * fails honestly instead of faking a reply. Adapter HTTP calls are
 * never reached here — missing-key errors throw before any fetch.
 */
import { Test } from '@nestjs/testing';
import { AiGatewayService } from '../ai-gateway.service';
import { UsageService, InMemoryUsageStore } from '../usage.service';
import { GroqAdapter, GROQ_MODELS } from '../providers/groq.adapter';
import { OpenRouterAdapter, OPENROUTER_MODELS } from '../providers/openrouter.adapter';
import { OllamaAdapter, OLLAMA_MODELS } from '../providers/ollama.adapter';
import {
  OPEN_SOURCE_MODELS,
  findOpenModel,
  openModelsForAccess,
} from '../open-source-models';
import { GeminiAdapter, GEMINI_MODELS } from '../providers/gemini.adapter';
import { ProviderKeyMissingError } from '../providers/provider.interface';
import {
  CircuitBreaker,
  DailyRequestCap,
  FREE_TIER_CHAIN_ARABIC,
  FREE_TIER_CHAIN_DEFAULT,
  configuredFreeTierProviders,
  isArabicHeavy,
  resolveFreeTierChain,
  truncateHistory,
} from '../free-tier';
import type { AiMessage } from '../providers/provider.interface';

const FREE_TIER_ENV_VARS = ['GROQ_API_KEY', 'GEMINI_API_KEY', 'GOOGLE_GEMINI_API_KEY', 'OPENROUTER_API_KEY'];

function clearFreeTierEnv(): Record<string, string | undefined> {
  const saved: Record<string, string | undefined> = {};
  for (const key of FREE_TIER_ENV_VARS) {
    saved[key] = process.env[key];
    delete process.env[key];
  }
  return saved;
}

function restoreEnv(saved: Record<string, string | undefined>): void {
  for (const key of FREE_TIER_ENV_VARS) {
    if (saved[key] === undefined) delete process.env[key];
    else process.env[key] = saved[key];
  }
}

describe('free-tier chain resolution', () => {
  it('orders the default chain Groq → Gemini → OpenRouter', () => {
    const chain = resolveFreeTierChain({
      arabicHeavy: false,
      configuredProviders: ['groq', 'gemini', 'openrouter'],
    });
    expect(chain).toEqual(FREE_TIER_CHAIN_DEFAULT);
    expect(chain[0]).toEqual({ provider: 'groq', model: 'openai/gpt-oss-120b' });
    expect(chain[1]).toEqual({ provider: 'gemini', model: 'gemini-2.5-flash' });
    expect(chain[2]).toEqual({ provider: 'openrouter', model: 'openrouter/free' });
  });

  it('starts Arabic-heavy chats on Groq Qwen, then the default chain', () => {
    const chain = resolveFreeTierChain({
      arabicHeavy: true,
      configuredProviders: ['groq', 'gemini', 'openrouter'],
    });
    expect(chain).toEqual(FREE_TIER_CHAIN_ARABIC);
    expect(chain[0]).toEqual({ provider: 'groq', model: 'qwen/qwen3.8-27b' });
    expect(chain[1].model).toBe('openai/gpt-oss-120b');
  });

  it('drops providers with no key configured, never faking them', () => {
    const chain = resolveFreeTierChain({
      arabicHeavy: false,
      configuredProviders: ['groq'],
    });
    expect(chain).toEqual([{ provider: 'groq', model: 'openai/gpt-oss-120b' }]);
    expect(
      resolveFreeTierChain({ arabicHeavy: false, configuredProviders: [] }),
    ).toEqual([]);
  });

  it('honours an explicit free-tier starting model', () => {
    const chain = resolveFreeTierChain({
      arabicHeavy: false,
      startModel: 'gemini-2.5-flash',
      configuredProviders: ['groq', 'gemini', 'openrouter'],
    });
    expect(chain[0]).toEqual({ provider: 'gemini', model: 'gemini-2.5-flash' });
    expect(chain).toHaveLength(2);
  });
});

describe('isArabicHeavy', () => {
  const msg = (content: string): AiMessage => ({ role: 'user', content });

  it('detects Arabic-heavy text', () => {
    expect(isArabicHeavy([msg('مرحبا، كيف حالك اليوم؟ أريد أن أتحدث معك')])).toBe(true);
  });

  it('does not flag English text', () => {
    expect(isArabicHeavy([msg('Hello, how are you today? I want to chat')])).toBe(false);
  });

  it('does not flag mostly-English mixed text', () => {
    expect(isArabicHeavy([msg('Hello world, this is a long English sentence with one مرحبا')])).toBe(false);
  });
});

describe('truncateHistory', () => {
  it('keeps system messages and the newest turns within budget, always keeping the last user message', () => {
    const messages: AiMessage[] = [
      { role: 'system', content: 'sys' },
      { role: 'user', content: 'old question one' },
      { role: 'assistant', content: 'old answer one' },
      { role: 'user', content: 'recent question' },
      { role: 'assistant', content: 'recent answer' },
      { role: 'user', content: 'latest question' },
    ];
    // 'sys' costs 5 tokens; budget 20 leaves 15 for the newest turns.
    const kept = truncateHistory(messages, 20);
    expect(kept[0]).toEqual(messages[0]); // system always kept
    expect(kept[kept.length - 1]).toEqual(messages[5]); // last user message always kept
    expect(kept).not.toContain(messages[1]); // oldest turn dropped
    expect(kept.length).toBeLessThan(messages.length);
  });

  it('returns an empty array for empty history', () => {
    expect(truncateHistory([], 100)).toEqual([]);
  });
});

describe('DailyRequestCap', () => {
  it('allows up to the limit, then refuses, per user per UTC day', () => {
    const cap = new DailyRequestCap();
    const day = new Date('2026-12-01T10:00:00Z');
    expect(cap.check('u1', 2, day).allowed).toBe(true);
    cap.record('u1', day);
    cap.record('u1', day);
    const after = cap.check('u1', 2, day);
    expect(after.allowed).toBe(false);
    expect(after.remaining).toBe(0);
    expect(after.used).toBe(2);
    // A different user is unaffected.
    expect(cap.check('u2', 2, day).allowed).toBe(true);
    // The next UTC day resets.
    expect(cap.check('u1', 2, new Date('2026-12-02T10:00:00Z')).allowed).toBe(true);
  });
});

describe('CircuitBreaker', () => {
  it('opens after 3 consecutive failures, closes after the cooldown, resets on success', () => {
    const breaker = new CircuitBreaker(3, 60_000);
    expect(breaker.canTry('groq', 1000)).toBe(true);
    breaker.recordFailure('groq', 1000);
    breaker.recordFailure('groq', 2000);
    expect(breaker.canTry('groq', 3000)).toBe(true);
    breaker.recordFailure('groq', 3000);
    expect(breaker.isOpen('groq', 3000)).toBe(true);
    expect(breaker.canTry('groq', 3000 + 59_999)).toBe(false);
    expect(breaker.canTry('groq', 3000 + 60_000)).toBe(true);
    breaker.recordFailure('groq', 70_000);
    breaker.recordSuccess('groq');
    expect(breaker.isOpen('groq', 71_000)).toBe(false);
  });
});

describe('free-tier adapters', () => {
  let saved: Record<string, string | undefined>;

  beforeEach(() => {
    saved = clearFreeTierEnv();
  });

  afterEach(() => restoreEnv(saved));

  it('Groq advertises its two free models without a key', async () => {
    const adapter = new GroqAdapter();
    expect(adapter.name).toBe('groq');
    expect(await adapter.listModels()).toEqual(GROQ_MODELS);
    expect(await adapter.supportsModel('openai/gpt-oss-120b')).toBe(true);
  });

  it('Groq chat without a key throws ProviderKeyMissingError naming GROQ_API_KEY', async () => {
    const adapter = new GroqAdapter();
    await expect(
      adapter.chat({ model: 'openai/gpt-oss-120b', messages: [{ role: 'user', content: 'hi' }] }),
    ).rejects.toThrow(ProviderKeyMissingError);
    await expect(
      adapter.chat({ model: 'openai/gpt-oss-120b', messages: [{ role: 'user', content: 'hi' }] }),
    ).rejects.toThrow('GROQ_API_KEY');
  });

  it('OpenRouter advertises its free model and refuses without a key', async () => {
    const adapter = new OpenRouterAdapter();
    expect(adapter.name).toBe('openrouter');
    expect(await adapter.listModels()).toEqual(OPENROUTER_MODELS);
    await expect(
      adapter.chat({ model: 'openrouter/free', messages: [{ role: 'user', content: 'hi' }] }),
    ).rejects.toThrow('OPENROUTER_API_KEY');
  });

  it('Gemini lists gemini-2.5-flash and accepts the GOOGLE_GEMINI_API_KEY alias', async () => {
    const adapter = new GeminiAdapter();
    expect(GEMINI_MODELS.map((m) => m.id)).toContain('gemini-2.5-flash');
    expect(await adapter.healthCheck()).toEqual(expect.objectContaining({ ok: false }));
    process.env.GOOGLE_GEMINI_API_KEY = 'test-alias-key';
    expect(await adapter.healthCheck()).toEqual(expect.objectContaining({ ok: true }));
  });

  it('configuredFreeTierProviders reflects env presence only', () => {
    expect(configuredFreeTierProviders()).toEqual([]);
    process.env.GROQ_API_KEY = 'test-key';
    expect(configuredFreeTierProviders()).toEqual(['groq']);
    process.env.GEMINI_API_KEY = 'test-key';
    expect(configuredFreeTierProviders()).toEqual(['groq', 'gemini']);
  });
});

describe('open-source model registry', () => {
  it('covers every model Ibrahim asked for, with a licence and an access route', () => {
    const ids = OPEN_SOURCE_MODELS.map((m) => m.id);
    for (const id of [
      'openai/gpt-oss-120b',
      'openai/gpt-oss-20b',
      'qwen/qwen3.8-27b',
      'deepseek-v4',
      'deepseek-v4.1-flash',
      'gemma3:12b',
      'gemma3:27b',
      'mistral-small3.1',
      'devstral',
      'phi4-mini',
      'glm-5.3-flash',
    ]) {
      expect(ids).toContain(id);
    }
    for (const m of OPEN_SOURCE_MODELS) {
      expect(m.licence).toBeTruthy();
      expect(m.access.length).toBeGreaterThan(0);
      expect(m.verifiedLive).toBe(false); // nothing here claims a live call
    }
  });

  it('records the expected licences', () => {
    expect(findOpenModel('openai/gpt-oss-120b')?.licence).toBe('Apache 2.0');
    expect(findOpenModel('qwen/qwen3.8-27b')?.licence).toBe('Apache 2.0');
    expect(findOpenModel('deepseek-v4')?.licence).toBe('MIT');
    expect(findOpenModel('phi4-mini')?.licence).toBe('MIT');
    expect(findOpenModel('mistral-small3.1')?.licence).toBe('Apache 2.0');
    expect(findOpenModel('devstral')?.licence).toBe('Apache 2.0');
    expect(findOpenModel('glm-5.3-flash')?.licence).toBe('MIT');
  });

  it('offers Qwen3 as the Arabic pick and Devstral as the coding pick', () => {
    expect(findOpenModel('qwen/qwen3.8-27b')?.bestFor).toMatch(/Arabic/);
    expect(findOpenModel('devstral')?.bestFor).toMatch(/Coding/);
    expect(openModelsForAccess('ollama').map((m) => m.id)).toContain('qwen3:8b');
    expect(openModelsForAccess('groq').map((m) => m.id)).toContain('openai/gpt-oss-20b');
  });

  it('Ollama advertises its local models without any key', async () => {
    const adapter = new OllamaAdapter();
    expect(adapter.name).toBe('ollama');
    expect(await adapter.listModels()).toEqual(OLLAMA_MODELS);
    expect(OLLAMA_MODELS.map((m) => m.id)).toContain('qwen3:8b');
    expect(OLLAMA_MODELS.map((m) => m.id)).toContain('gemma3:12b');
    expect(OLLAMA_MODELS.map((m) => m.id)).toContain('phi4-mini');
  });

  it('Groq also serves gpt-oss-20b, the lighter reasoning model', async () => {
    expect(GROQ_MODELS.map((m) => m.id)).toContain('openai/gpt-oss-20b');
    const adapter = new GroqAdapter();
    expect(await adapter.supportsModel('openai/gpt-oss-20b')).toBe(true);
  });
});

describe('AiGatewayService free-tier (no keys configured)', () => {
  let gateway: AiGatewayService;
  let saved: Record<string, string | undefined>;

  beforeEach(async () => {
    saved = clearFreeTierEnv();
    const m = await Test.createTestingModule({
      providers: [
        AiGatewayService,
        { provide: UsageService, useFactory: () => new UsageService(new InMemoryUsageStore()) },
      ],
    }).compile();
    gateway = m.get(AiGatewayService);
  });

  afterEach(() => restoreEnv(saved));

  it('reports the free-tier chain with no providers configured', () => {
    const status = gateway.freeTierStatus();
    expect(status.chainDefault[0]).toEqual({ provider: 'groq', model: 'openai/gpt-oss-120b' });
    expect(status.configuredProviders).toEqual([]);
    expect(status.dailyRequestLimit).toBeGreaterThan(0);
    expect(status.providerDailyRequestLimits.groq).toBe(1000);
  });

  it('refuses free-tier chat with a clear error when nothing is configured (never fakes a reply)', async () => {
    await expect(
      gateway.chatFreeTier(
        { model: 'openai/gpt-oss-120b', messages: [{ role: 'user', content: 'hi' }] },
        { userId: 'u1' },
      ),
    ).rejects.toThrow('No free-tier AI provider is configured');
  });

  it('lists only the free-tier models whose provider is configured via listModels', async () => {
    process.env.GROQ_API_KEY = 'gsk_test';
    process.env.GEMINI_API_KEY = 'AIza_test';
    process.env.OPENROUTER_API_KEY = 'sk-or-v1_test';
    const ids = (await gateway.listModels()).map((m) => m.id);
    // Servable in this deployment.
    expect(ids).toContain('openai/gpt-oss-120b');
    expect(ids).toContain('openai/gpt-oss-20b');
    expect(ids).toContain('qwen/qwen3.8-27b');
    expect(ids).toContain('gemini-2.5-flash');
    expect(ids).toContain('openrouter/free');
    // Never offered: no Anthropic key and no Ollama server are
    // configured, so their models must not appear in the app's picker.
    expect(ids).not.toContain('claude-sonnet-4-5');
    expect(ids).not.toContain('claude-opus-4-1');
    expect(ids).not.toContain('claude-haiku-4-5');
    expect(ids).not.toContain('qwen3:8b');
    expect(ids).not.toContain('gemma3:12b');
  });
});
