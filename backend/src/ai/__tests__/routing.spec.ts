/**
 * BlablaX — AI Gateway unit tests: routing & failover selection.
 *
 * Jest-style (`describe`/`it`/`expect`). Run in CI once the backend
 * Jest config lands (`npm test` in `backend/`). The same assertions are
 * mirrored in the standalone runner `run-tests.ts`, which can be
 * executed now without any installed dependencies:
 *   node --experimental-transform-types src/ai/__tests__/run-tests.ts
 */
import { selectRoute, nextFailoverCandidate, isFailoverEligible, estimateCostUsd } from '../model-registry';
import { ProviderRequestError } from '../providers/provider.interface';
import type { AiModelInfo } from '../providers/provider.interface';

const model = (id: string, provider: string): AiModelInfo => ({
  id,
  provider,
  displayName: id,
  contextWindow: 128_000,
  maxOutputTokens: 4096,
  supportsStreaming: true,
  supportsVision: false,
  supportsTools: true,
  inputPricePer1k: 0.002,
  outputPricePer1k: 0.01,
  premium: false,
  enabled: true,
});

describe('selectRoute', () => {
  const ctx = {
    modelId: 'gpt-4o',
    enabledProviders: ['openai', 'compatible'],
    providerModels: new Map([
      ['openai', [model('gpt-4o', 'openai')]],
      ['compatible', [model('gpt-4o', 'compatible')]],
    ]),
  };

  it('returns the primary provider first and the failover second', () => {
    const route = selectRoute(ctx);
    expect(route).toHaveLength(2);
    expect(route[0].provider).toBe('openai');
    expect(route[0].failoverDepth).toBe(0);
    expect(route[1].provider).toBe('compatible');
    expect(route[1].failoverDepth).toBe(1);
  });

  it('skips providers that do not serve the model', () => {
    const route = selectRoute({
      ...ctx,
      providerModels: new Map([['openai', [model('gpt-4o', 'openai')]], ['compatible', []]]),
    });
    expect(route).toHaveLength(1);
    expect(route[0].provider).toBe('openai');
  });

  it('throws when no enabled provider can serve the model', () => {
    expect(() =>
      selectRoute({ ...ctx, modelId: 'does-not-exist' }),
    ).toThrow('No enabled provider can serve model');
  });

  it('honours an explicit admin route order', () => {
    const route = selectRoute({
      ...ctx,
      routes: [{ modelId: 'gpt-4o', providers: ['compatible', 'openai'] }],
    });
    expect(route[0].provider).toBe('compatible');
    expect(route[1].provider).toBe('openai');
  });

  it('does not silently fall back to a different model', () => {
    // A request for gpt-4o must never be served by gpt-4o-mini: it throws.
    expect(() =>
      selectRoute({
        modelId: 'gpt-4o',
        enabledProviders: ['openai'],
        providerModels: new Map([['openai', [model('gpt-4o-mini', 'openai')]]]),
      }),
    ).toThrow('No enabled provider can serve model');
  });
});

describe('nextFailoverCandidate', () => {
  it('advances and returns null when candidates are exhausted', () => {
    const route = selectRoute({
      modelId: 'gpt-4o',
      enabledProviders: ['openai', 'compatible'],
      providerModels: new Map([
        ['openai', [model('gpt-4o', 'openai')]],
        ['compatible', [model('gpt-4o', 'compatible')]],
      ]),
    });
    expect(nextFailoverCandidate(route, 0)?.provider).toBe('compatible');
    expect(nextFailoverCandidate(route, 1)).toBeNull();
  });
});

describe('isFailoverEligible', () => {
  it('treats 429 and 5xx as failover-eligible', () => {
    expect(isFailoverEligible(new ProviderRequestError('slow', 429))).toBe(true);
    expect(isFailoverEligible(new ProviderRequestError('bad gateway', 502))).toBe(true);
    expect(isFailoverEligible(new ProviderRequestError('credits depleted', 402))).toBe(true);
  });

  it('treats 401 / 400 as NOT failover-eligible (fail fast)', () => {
    expect(isFailoverEligible(new ProviderRequestError('bad key', 401))).toBe(false);
    expect(isFailoverEligible(new ProviderRequestError('bad request', 400))).toBe(false);
  });

  it('treats network / timeout errors as failover-eligible', () => {
    expect(isFailoverEligible(new Error('fetch failed'))).toBe(true);
    expect(isFailoverEligible(new Error('The operation timed out'))).toBe(true);
  });
});

describe('estimateCostUsd', () => {
  it('prices input and output tokens from the registry', () => {
    const m = model('gpt-4o', 'openai');
    // 1000 prompt tokens @ $0.002 + 1000 completion @ $0.01 = $0.012
    expect(estimateCostUsd(m, 1000, 1000)).toBeCloseTo(0.012);
  });
});
