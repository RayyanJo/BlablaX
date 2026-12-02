/**
 * Media upload-complete spec (Phase 5–8).
 *
 * POST /media/:id/complete flips an asset from `uploading` to `ready`
 * after the client PUTs the file to the presigned URL. The asset must
 * belong to the caller (403 otherwise) and must exist (404 otherwise).
 * Completing an already-ready asset is idempotent. S3 is not
 * configured in tests, so presign still fails with a clear config
 * error (no fake signed URL) — the complete flow is tested against
 * assets recorded directly in the repository.
 */
import { Test } from '@nestjs/testing';
import { ConfigModule } from '@nestjs/config';
import configuration from '../config/configuration';
import { MediaService } from './media.service';
import { MEDIA_REPOSITORY } from '../database/repositories';
import { InMemoryMediaRepository } from '../database/in-memory-repositories';
import { closeTestApp, createTestApp, http, registerUser, TestApp } from '../test-utils';

describe('MediaService.completeUpload', () => {
  let svc: MediaService;
  let repo: InMemoryMediaRepository;

  beforeEach(async () => {
    repo = new InMemoryMediaRepository();
    const m = await Test.createTestingModule({
      imports: [ConfigModule.forRoot({ load: [configuration] })],
      providers: [MediaService, { provide: MEDIA_REPOSITORY, useValue: repo }],
    }).compile();
    svc = m.get(MediaService);
  });

  it('completes an owned uploading asset, idempotently', async () => {
    const asset = await repo.create({ s3Key: 'u1/key.png', ownerId: 'u1', mimeType: 'image/png', fileName: 'a.png', fileSizeBytes: 10, mediaType: 'image' });
    expect(asset.status).toBe('uploading');
    const done = await svc.completeUpload(asset.id, 'u1');
    expect(done.status).toBe('ready');
    expect((await svc.completeUpload(asset.id, 'u1')).status).toBe('ready'); // idempotent
  });

  it('rejects unknown assets (404), other owners (403), and failed assets (400)', async () => {
    const asset = await repo.create({ s3Key: 'u1/key2.png', ownerId: 'u1', mimeType: 'image/png', fileName: 'b.png', fileSizeBytes: 10, mediaType: 'image' });
    await expect(svc.completeUpload('no-such-id', 'u1')).rejects.toThrow(/not found/i);
    await expect(svc.completeUpload(asset.id, 'u2')).rejects.toThrow(/another user/);
    await repo.markFailed(asset.id);
    await expect(svc.completeUpload(asset.id, 'u1')).rejects.toThrow(/Cannot complete/);
  });
});

describe('MediaController (HTTP)', () => {
  let t: TestApp;
  beforeEach(async () => { t = await createTestApp(); });
  afterEach(async () => { await closeTestApp(t); });

  it('requires auth, returns 404 for unknown assets, and never fakes a presigned URL without S3', async () => {
    const u = await registerUser(t, 'media-user@blablax.test');
    await http(t).post('/api/v1/media/nope/complete').expect(401);
    await http(t)
      .post('/api/v1/media/nope/complete')
      .set('Authorization', `Bearer ${u.token}`)
      .expect(404);
    // S3 is unconfigured in this env: presign fails clearly, no fake URL.
    const presign = await http(t)
      .post('/api/v1/media/presign')
      .set('Authorization', `Bearer ${u.token}`)
      .send({ filename: 'a.png', contentType: 'image/png', sizeBytes: 100 })
      .expect(400);
    expect(presign.body.message).toMatch(/S3 storage is not configured/);
  });
});
