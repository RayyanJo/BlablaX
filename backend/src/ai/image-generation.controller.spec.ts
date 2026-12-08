/**
 * Image generation HTTP spec (Round 1, item 15): POST /ai/image/generate.
 *
 * Exercises the real controller + JWT guard + quota store (in-memory in
 * tests) end to end. The success path needs S3/Pollinations, so it is
 * covered by the service spec (image-generation.service.spec.ts) with a
 * mocked fetch + MediaService; here the quota and validation paths are
 * verified through HTTP, where they fail BEFORE any provider or S3 call.
 *
 * - No token -> 401.
 * - Empty / over-long prompt, bad size -> 400 with a clear message.
 * - 10 generations recorded today -> 429 with the quota message, and
 *   the provider is never reached.
 */
import { IMAGE_GENERATION_STORE, IMAGE_GENERATION_DAILY_LIMIT, ImageGenerationStore } from './image-generation.service';
import { closeTestApp, createTestApp, http, registerUser, TestApp } from '../test-utils';

describe('POST /ai/image/generate (real JWT auth)', () => {
  let t: TestApp;
  let store: ImageGenerationStore;

  beforeEach(async () => {
    t = await createTestApp();
    store = t.app.get<ImageGenerationStore>(IMAGE_GENERATION_STORE);
  });

  afterEach(async () => { await closeTestApp(t); });

  it('rejects the endpoint without a token (401)', async () => {
    await http(t).post('/api/v1/ai/image/generate').send({ prompt: 'a cat' }).expect(401);
  });

  it('rejects an empty prompt (400)', async () => {
    const u = await registerUser(t, 'img-empty@blablax.test');
    const res = await http(t)
      .post('/api/v1/ai/image/generate')
      .set('Authorization', `Bearer ${u.token}`)
      .send({ prompt: '   ' })
      .expect(400);
    expect(res.body.message).toMatch(/prompt is required/i);
  });

  it('rejects a prompt over 1000 chars (400)', async () => {
    const u = await registerUser(t, 'img-long@blablax.test');
    const res = await http(t)
      .post('/api/v1/ai/image/generate')
      .set('Authorization', `Bearer ${u.token}`)
      .send({ prompt: 'x'.repeat(1001) })
      .expect(400);
    expect(res.body.message).toMatch(/too long/);
  });

  it('rejects an unknown size (400)', async () => {
    const u = await registerUser(t, 'img-size@blablax.test');
    const res = await http(t)
      .post('/api/v1/ai/image/generate')
      .set('Authorization', `Bearer ${u.token}`)
      .send({ prompt: 'a cat', size: '999x999' })
      .expect(400);
    expect(res.body.message).toMatch(/size must be/);
  });

  it('returns 429 when the 10/day quota is already used', async () => {
    const u = await registerUser(t, 'img-quota@blablax.test');
    for (let i = 0; i < IMAGE_GENERATION_DAILY_LIMIT; i++) {
      await store.record(u.userId, `media-${i}`);
    }
    const res = await http(t)
      .post('/api/v1/ai/image/generate')
      .set('Authorization', `Bearer ${u.token}`)
      .send({ prompt: 'a cat' })
      .expect(429);
    expect(res.body.message).toMatch(/Daily image generation limit reached \(10\/10/);
  });

  // NOTE: the quota-passing success path needs live S3 + Pollinations,
  // so it is covered by the service spec
  // (image-generation.service.spec.ts) with a mocked fetch +
  // MediaService — not here, where a real provider call would make the
  // suite slow and network-dependent.
});
