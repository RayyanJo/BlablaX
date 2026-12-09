/**
 * Reliability round — item 8a (story media id) + item 8c (story ids).
 *
 * Fail-first: a malformed story media id must be a clean 400 (never a
 * 500 from the uuid column), and a malformed story id a clean 404.
 * Uses the real MediaService (in-memory repos) so the guard lives on
 * the real code path, not on a stub.
 */
import { Test } from '@nestjs/testing';
import { ConfigModule } from '@nestjs/config';
import configuration from '../config/configuration';
import { StoriesService } from './stories.service';
import { MediaService } from '../media/media.service';
import { MEDIA_REPOSITORY, STORY_REPOSITORY } from '../database/repositories';
import { InMemoryMediaRepository, InMemoryStoryRepository } from '../database/in-memory-repositories';

describe('StoriesService — bad ids (reliability items 8a + 8c)', () => {
  let stories: StoriesService;
  let mediaRepo: InMemoryMediaRepository;

  beforeEach(async () => {
    mediaRepo = new InMemoryMediaRepository();
    const m = await Test.createTestingModule({
      imports: [ConfigModule.forRoot({ load: [configuration] })],
      providers: [
        MediaService,
        { provide: MEDIA_REPOSITORY, useValue: mediaRepo },
        { provide: STORY_REPOSITORY, useValue: new InMemoryStoryRepository() },
        StoriesService,
      ],
    }).compile();
    stories = m.get(StoriesService);
  });

  it('create with a malformed mediaId → 400, never 500', async () => {
    await expect(stories.create('u1', 'not-a-uuid')).rejects.toThrow(
      /Media asset must exist, be ready, and belong to the sender/,
    );
  });

  it('create with a well-formed but unknown mediaId → 400', async () => {
    await expect(stories.create('u1', '11111111-1111-4111-8111-111111111111')).rejects.toThrow(
      /Media asset must exist, be ready, and belong to the sender/,
    );
  });

  it('create with a ready asset the caller owns still works', async () => {
    const asset = await mediaRepo.create({
      s3Key: 'u1/2026-12-09/pic.png',
      ownerId: 'u1',
      mimeType: 'image/png',
      fileName: 'pic.png',
      fileSizeBytes: 100,
      mediaType: 'image',
    });
    await mediaRepo.markReady(asset.id);
    const story = await stories.create('u1', asset.id, 'hello');
    expect(story.mediaAssetId).toBe(asset.id);
    expect(story.mediaType).toBe('image');
  });

  it('remove with a malformed id → 404, never 500', async () => {
    await expect(stories.remove('not-a-uuid', 'u1')).rejects.toThrow('Story not found');
  });

  it('remove with a well-formed but unknown id → 404', async () => {
    await expect(stories.remove('22222222-2222-4222-8222-222222222222', 'u1')).rejects.toThrow(
      'Story not found',
    );
  });
});
