/**
 * Reliability round — item 8c (media ids): a malformed (non-UUID) media
 * id must 404 (download / complete / lookup) or 400 (the ready+owned
 * gate), never 500 from the Postgres uuid column. Uses the real
 * MediaService over the in-memory repository so the guard is exercised
 * on the real code path.
 */
import { Test } from '@nestjs/testing';
import { ConfigModule } from '@nestjs/config';
import configuration from '../config/configuration';
import { MediaService } from './media.service';
import { MEDIA_REPOSITORY } from '../database/repositories';
import { InMemoryMediaRepository } from '../database/in-memory-repositories';

describe('MediaService — malformed ids (reliability item 8c)', () => {
  let svc: MediaService;

  beforeEach(async () => {
    const m = await Test.createTestingModule({
      imports: [ConfigModule.forRoot({ load: [configuration] })],
      providers: [MediaService, { provide: MEDIA_REPOSITORY, useValue: new InMemoryMediaRepository() }],
    }).compile();
    svc = m.get(MediaService);
  });

  it('findAssetById with a non-UUID id returns undefined (never throws)', async () => {
    await expect(svc.findAssetById('not-a-uuid')).resolves.toBeUndefined();
  });

  it('downloadUrl with a non-UUID id → 404', async () => {
    await expect(svc.downloadUrl('not-a-uuid', 'u1')).rejects.toThrow('Media asset not found');
  });

  it('completeUpload with a non-UUID id → 404', async () => {
    await expect(svc.completeUpload('not-a-uuid', 'u1')).rejects.toThrow('Media asset not found');
  });

  it('requireReadyOwnedAsset with a non-UUID id → 400', async () => {
    await expect(svc.requireReadyOwnedAsset('not-a-uuid', 'u1')).rejects.toThrow(
      /Media asset must exist, be ready, and belong to the sender/,
    );
  });

  it('well-formed but unknown ids keep their existing 404/400 behaviour', async () => {
    const unknown = '33333333-3333-4333-8333-333333333333';
    await expect(svc.findAssetById(unknown)).resolves.toBeUndefined();
    await expect(svc.downloadUrl(unknown, 'u1')).rejects.toThrow('Media asset not found');
    await expect(svc.completeUpload(unknown, 'u1')).rejects.toThrow('Media asset not found');
    await expect(svc.requireReadyOwnedAsset(unknown, 'u1')).rejects.toThrow(
      /Media asset must exist, be ready, and belong to the sender/,
    );
  });
});
