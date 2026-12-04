/**
 * Phase 1 batch B — media (HTTP spec).
 *
 * Boots the real AppModule (in-memory repos, no live DB/Redis/S3) with
 * DUMMY S3 credentials set via process.env before boot, so getSignedUrl
 * produces real presigned URLs by local HMAC signing (no network, no
 * real B2 access). The dummy keys are test-only and are removed after
 * the suite; other spec files run in their own workers.
 *
 * Covers: GET /media/:id/url auth matrix, message media validation +
 * mediaUrl enrichment (incl. the new `video` type), stories CRUD +
 * expiry filtering, user avatar set + resolution, group avatar set.
 */
import { MEDIA_REPOSITORY, STORY_REPOSITORY } from '../database/repositories';
import type { MediaRepository, StoryRepository } from '../database/repositories';
import { closeTestApp, createTestApp, http, registerUser, TestApp } from '../test-utils';

describe('Batch B — media / stories / avatars (HTTP)', () => {
  let t: TestApp;
  let mediaRepo: MediaRepository;
  let storyRepo: StoryRepository;

  beforeAll(() => {
    process.env.S3_ACCESS_KEY = 'test-access-key';
    process.env.S3_SECRET_KEY = 'test-secret-key';
  });
  afterAll(() => {
    delete process.env.S3_ACCESS_KEY;
    delete process.env.S3_SECRET_KEY;
  });

  beforeEach(async () => {
    t = await createTestApp();
    mediaRepo = t.app.get(MEDIA_REPOSITORY);
    storyRepo = t.app.get(STORY_REPOSITORY);
  });
  afterEach(async () => { await closeTestApp(t); });

  /** A ready asset owned by `ownerId` (recorded directly in the repo — no real S3 PUT in tests). */
  async function readyAsset(ownerId: string, mimeType = 'image/png', fileName = 'a.png') {
    const a = await mediaRepo.create({ s3Key: `${ownerId}/2026-12-04/${fileName}`, ownerId, mimeType, fileName, fileSizeBytes: 100, mediaType: mimeType.startsWith('image/') ? 'image' : mimeType.startsWith('video/') ? 'video' : 'audio' });
    await mediaRepo.markReady(a.id);
    return a;
  }
  async function uploadingAsset(ownerId: string) {
    return mediaRepo.create({ s3Key: `${ownerId}/2026-12-04/pending.png`, ownerId, mimeType: 'image/png', fileName: 'pending.png', fileSizeBytes: 100, mediaType: 'image' });
  }
  async function groupWith(a: { token: string }, bUserId: string) {
    const res = await http(t).post('/api/v1/conversations').set('Authorization', `Bearer ${a.token}`).send({ type: 'group', participantIds: [bUserId], title: 'Team' }).expect(201);
    return res.body as { id: string };
  }

  describe('GET /media/:id/url — auth matrix', () => {
    it('owner 200s with a presigned URL; stranger and unknown ids 404; unready assets 404 even for the owner', async () => {
      const a = await registerUser(t, 'url-a@blablax.test');
      const c = await registerUser(t, 'url-c@blablax.test');
      const asset = await readyAsset(a.userId);
      const pending = await uploadingAsset(a.userId);

      await http(t).get('/api/v1/media/no-such-id/url').set('Authorization', `Bearer ${a.token}`).expect(404);
      await http(t).get(`/api/v1/media/${asset.id}/url`).expect(401);
      const own = await http(t).get(`/api/v1/media/${asset.id}/url`).set('Authorization', `Bearer ${a.token}`).expect(200);
      expect(own.body.expiresInSeconds).toBe(900);
      expect(own.body.url).toContain(asset.s3Key);
      await http(t).get(`/api/v1/media/${asset.id}/url`).set('Authorization', `Bearer ${c.token}`).expect(404);
      await http(t).get(`/api/v1/media/${pending.id}/url`).set('Authorization', `Bearer ${a.token}`).expect(404);
    });

    it('a conversation participant may download message media; a stranger may not', async () => {
      const a = await registerUser(t, 'url2-a@blablax.test');
      const b = await registerUser(t, 'url2-b@blablax.test');
      const c = await registerUser(t, 'url2-c@blablax.test');
      const conv = await groupWith(a, b.userId);
      const asset = await readyAsset(a.userId);
      const sent = await http(t)
        .post(`/api/v1/conversations/${conv.id}/messages`)
        .set('Authorization', `Bearer ${a.token}`)
        .send({ type: 'image', mediaId: asset.id })
        .expect(201);
      expect(sent.body.mediaUrl).toContain(asset.s3Key);
      await http(t).get(`/api/v1/media/${asset.id}/url`).set('Authorization', `Bearer ${b.token}`).expect(200);
      await http(t).get(`/api/v1/media/${asset.id}/url`).set('Authorization', `Bearer ${c.token}`).expect(404);
    });

    it('an avatar asset is downloadable by any authenticated user; own story media only by its owner', async () => {
      const a = await registerUser(t, 'url3-a@blablax.test');
      const c = await registerUser(t, 'url3-c@blablax.test');
      const avatarAsset = await readyAsset(a.userId, 'image/png', 'avatar.png');
      await http(t).post('/api/v1/users/me/avatar').set('Authorization', `Bearer ${a.token}`).send({ mediaId: avatarAsset.id }).expect(201);
      await http(t).get(`/api/v1/media/${avatarAsset.id}/url`).set('Authorization', `Bearer ${c.token}`).expect(200);

      const storyAsset = await readyAsset(a.userId, 'image/png', 'story.png');
      await http(t).post('/api/v1/stories').set('Authorization', `Bearer ${a.token}`).send({ mediaId: storyAsset.id }).expect(201);
      await http(t).get(`/api/v1/media/${storyAsset.id}/url`).set('Authorization', `Bearer ${a.token}`).expect(200);
      await http(t).get(`/api/v1/media/${storyAsset.id}/url`).set('Authorization', `Bearer ${c.token}`).expect(404);
    });
  });

  describe('message media validation + mediaUrl', () => {
    it('rejects unready, foreign and missing assets with 400; accepts the video type', async () => {
      const a = await registerUser(t, 'val-a@blablax.test');
      const b = await registerUser(t, 'val-b@blablax.test');
      const conv = await groupWith(a, b.userId);
      const pending = await uploadingAsset(a.userId);
      const foreign = await readyAsset(b.userId);

      for (const bad of [pending.id, foreign.id, 'no-such-asset']) {
        await http(t)
          .post(`/api/v1/conversations/${conv.id}/messages`)
          .set('Authorization', `Bearer ${a.token}`)
          .send({ type: 'image', mediaId: bad })
          .expect(400);
      }
      // Text messages never touch the media gate.
      await http(t).post(`/api/v1/conversations/${conv.id}/messages`).set('Authorization', `Bearer ${a.token}`).send({ type: 'text', content: 'hi' }).expect(201);

      const video = await readyAsset(a.userId, 'video/mp4', 'clip.mp4');
      const sent = await http(t)
        .post(`/api/v1/conversations/${conv.id}/messages`)
        .set('Authorization', `Bearer ${a.token}`)
        .send({ type: 'video', mediaId: video.id })
        .expect(201);
      expect(sent.body.type).toBe('video');
      expect(sent.body.mediaUrl).toContain(video.s3Key);
      const listed = await http(t).get(`/api/v1/conversations/${conv.id}/messages`).set('Authorization', `Bearer ${b.token}`).expect(200);
      const videoMsg = listed.body.find((m: any) => m.type === 'video');
      expect(videoMsg.mediaUrl).toContain(video.s3Key);
      const textMsg = listed.body.find((m: any) => m.type === 'text');
      expect(textMsg.mediaUrl).toBeUndefined();
    });
  });

  describe('stories', () => {
    it('creates (201, expires ~24h), feeds caller-first, lists mine, and deletes', async () => {
      const a = await registerUser(t, 'story-a@blablax.test');
      const b = await registerUser(t, 'story-b@blablax.test');
      const assetA = await readyAsset(a.userId, 'image/png', 'sa.png');
      const assetB = await readyAsset(b.userId, 'image/png', 'sb.png');

      const created = await http(t).post('/api/v1/stories').set('Authorization', `Bearer ${a.token}`).send({ mediaId: assetA.id, caption: 'hello' }).expect(201);
      const expiresIn = new Date(created.body.expiresAt).getTime() - new Date(created.body.createdAt).getTime();
      expect(Math.abs(expiresIn - 24 * 60 * 60 * 1000)).toBeLessThan(60_000);
      await http(t).post('/api/v1/stories').set('Authorization', `Bearer ${b.token}`).send({ mediaId: assetB.id }).expect(201);

      const feed = await http(t).get('/api/v1/stories/feed').set('Authorization', `Bearer ${a.token}`).expect(200);
      expect(feed.body).toHaveLength(2);
      expect(feed.body[0].user.id).toBe(a.userId); // caller's own group first
      expect(feed.body[0].stories[0].mediaType).toBe('image');
      expect(feed.body[0].stories[0].mediaUrl).toContain(assetA.s3Key);
      expect(feed.body[1].user.id).toBe(b.userId);

      const feedB = await http(t).get('/api/v1/stories/feed').set('Authorization', `Bearer ${b.token}`).expect(200);
      expect(feedB.body[0].user.id).toBe(b.userId); // first for B too

      const mine = await http(t).get('/api/v1/stories/mine').set('Authorization', `Bearer ${a.token}`).expect(200);
      expect(mine.body).toHaveLength(1);
      expect(mine.body[0].id).toBe(created.body.id);

      // Non-owner delete is 404 (fail closed); owner delete works.
      await http(t).delete(`/api/v1/stories/${created.body.id}`).set('Authorization', `Bearer ${b.token}`).expect(404);
      const del = await http(t).delete(`/api/v1/stories/${created.body.id}`).set('Authorization', `Bearer ${a.token}`).expect(200);
      expect(del.body).toEqual({ deleted: true, storyId: created.body.id });
      await http(t).delete(`/api/v1/stories/${created.body.id}`).set('Authorization', `Bearer ${a.token}`).expect(404);
      expect((await http(t).get('/api/v1/stories/mine').set('Authorization', `Bearer ${a.token}`).expect(200)).body).toHaveLength(0);
    });

    it('rejects audio assets, foreign/unready assets and over-long captions; expired stories never appear', async () => {
      const a = await registerUser(t, 'story2-a@blablax.test');
      const b = await registerUser(t, 'story2-b@blablax.test');
      const audio = await readyAsset(a.userId, 'audio/mpeg', 'note.mp3');
      await http(t).post('/api/v1/stories').set('Authorization', `Bearer ${a.token}`).send({ mediaId: audio.id }).expect(400);
      const foreign = await readyAsset(b.userId);
      await http(t).post('/api/v1/stories').set('Authorization', `Bearer ${a.token}`).send({ mediaId: foreign.id }).expect(400);
      const pending = await uploadingAsset(a.userId);
      await http(t).post('/api/v1/stories').set('Authorization', `Bearer ${a.token}`).send({ mediaId: pending.id }).expect(400);
      const img = await readyAsset(a.userId);
      await http(t).post('/api/v1/stories').set('Authorization', `Bearer ${a.token}`).send({ mediaId: img.id, caption: 'x'.repeat(501) }).expect(400);

      // An already-expired story (recorded directly) is filtered from feed and mine.
      const expiredAsset = await readyAsset(a.userId, 'image/png', 'old.png');
      await storyRepo.create({ userId: a.userId, mediaAssetId: expiredAsset.id, mediaType: 'image', expiresAt: new Date(Date.now() - 1000) });
      const live = await readyAsset(a.userId, 'image/png', 'live.png');
      await http(t).post('/api/v1/stories').set('Authorization', `Bearer ${a.token}`).send({ mediaId: live.id }).expect(201);
      const mine = await http(t).get('/api/v1/stories/mine').set('Authorization', `Bearer ${a.token}`).expect(200);
      expect(mine.body).toHaveLength(1);
      expect(mine.body[0].mediaUrl).toContain(live.s3Key);
      const feed = await http(t).get('/api/v1/stories/feed').set('Authorization', `Bearer ${a.token}`).expect(200);
      expect(feed.body).toHaveLength(1);
      expect(feed.body[0].stories).toHaveLength(1);
    });
  });

  describe('avatars', () => {
    it('sets a media avatar, resolves it on me/public, and keeps PATCH https avatars working', async () => {
      const a = await registerUser(t, 'av-a@blablax.test');
      const b = await registerUser(t, 'av-b@blablax.test');
      const asset = await readyAsset(a.userId, 'image/png', 'me.png');
      const foreign = await readyAsset(b.userId);
      await http(t).post('/api/v1/users/me/avatar').set('Authorization', `Bearer ${a.token}`).send({ mediaId: foreign.id }).expect(400);
      await http(t).post('/api/v1/users/me/avatar').set('Authorization', `Bearer ${a.token}`).send({ mediaId: 'no-such' }).expect(400);

      const set = await http(t).post('/api/v1/users/me/avatar').set('Authorization', `Bearer ${a.token}`).send({ mediaId: asset.id }).expect(201);
      expect(set.body.avatarUrl).toContain(asset.s3Key);
      const me = await http(t).get('/api/v1/users/me').set('Authorization', `Bearer ${a.token}`).expect(200);
      expect(me.body.avatarUrl).toContain(asset.s3Key);
      const pub = await http(t).get(`/api/v1/users/${a.userId}/public`).set('Authorization', `Bearer ${b.token}`).expect(200);
      expect(pub.body.avatarUrl).toContain(asset.s3Key);
      expect(pub.body.email).toBeUndefined();

      // Plain https avatar via PATCH still works and passes through unresolved.
      await http(t).patch('/api/v1/users/me').set('Authorization', `Bearer ${b.token}`).send({ avatarUrl: 'https://cdn.example/b.png' }).expect(200);
      const meB = await http(t).get('/api/v1/users/me').set('Authorization', `Bearer ${b.token}`).expect(200);
      expect(meB.body.avatarUrl).toBe('https://cdn.example/b.png');
    });

    it('group picture: owner sets it, members get 403, strangers get 403, unknown conversation 404', async () => {
      const a = await registerUser(t, 'gav-a@blablax.test');
      const b = await registerUser(t, 'gav-b@blablax.test');
      const c = await registerUser(t, 'gav-c@blablax.test');
      const conv = await groupWith(a, b.userId);
      const asset = await readyAsset(a.userId, 'image/png', 'group.png');
      const foreign = await readyAsset(b.userId);

      await http(t).post(`/api/v1/conversations/${conv.id}/avatar`).set('Authorization', `Bearer ${b.token}`).send({ mediaId: foreign.id }).expect(403);
      await http(t).post(`/api/v1/conversations/${conv.id}/avatar`).set('Authorization', `Bearer ${c.token}`).send({ mediaId: asset.id }).expect(403);
      await http(t).post('/api/v1/conversations/no-such/avatar').set('Authorization', `Bearer ${a.token}`).send({ mediaId: asset.id }).expect(404);
      await http(t).post(`/api/v1/conversations/${conv.id}/avatar`).set('Authorization', `Bearer ${a.token}`).send({ mediaId: foreign.id }).expect(400);

      const set = await http(t).post(`/api/v1/conversations/${conv.id}/avatar`).set('Authorization', `Bearer ${a.token}`).send({ mediaId: asset.id }).expect(201);
      expect(set.body.avatarUrl).toContain(asset.s3Key);
      const got = await http(t).get(`/api/v1/conversations/${conv.id}`).set('Authorization', `Bearer ${b.token}`).expect(200);
      expect(got.body.avatarUrl).toContain(asset.s3Key);
      // The group avatar asset is downloadable by any authenticated user (avatar reference).
      await http(t).get(`/api/v1/media/${asset.id}/url`).set('Authorization', `Bearer ${c.token}`).expect(200);
    });
  });
});
