/**
 * Phase 1 batch B — service-level media behaviour WITHOUT S3 configured.
 *
 * - Message media validation (unready / foreign / missing -> 400) and
 *   mediaUrl enrichment (null when no presigned URL can be produced —
 *   never a fake URL) are exercised with a MediaService built on a
 *   ConfigService stub with empty S3 keys.
 * - GET /media/:id/url authorization is checked before any signing, so
 *   a stranger still gets 404 while the owner gets the honest config
 *   error (400) — auth ordering matters.
 * - With dummy S3 keys, downloadUrl returns a real locally-signed URL.
 */
import type { ConfigService } from '@nestjs/config';
import { MediaService } from '../media/media.service';
import { MessagesService } from '../messages/messages.service';
import { MessageType } from '../messages/dto';
import { ConversationsService } from '../conversations/conversations.service';
import { ConversationType } from '../conversations/dto';
import {
  InMemoryConversationRepository,
  InMemoryMediaRepository,
  InMemoryMessageRepository,
  InMemoryStoryRepository,
  InMemoryUserRepository,
} from '../database/in-memory-repositories';
import { InMemoryOfflineQueueStore } from '../database/offline-queue-store';

function configStub(s3Keys: boolean): ConfigService {
  const values: Record<string, unknown> = {
    's3.accessKey': s3Keys ? 'test-access-key' : '',
    's3.secretKey': s3Keys ? 'test-secret-key' : '',
    's3.bucket': 'blablax-media',
    's3.region': 'us-east-1',
    's3.endpoint': 'http://localhost:9000',
    's3.forcePathStyle': true,
  };
  return { get: (key: string) => values[key] } as unknown as ConfigService;
}

describe('Batch B — media validation + enrichment without S3', () => {
  async function setup() {
    const mediaRepo = new InMemoryMediaRepository();
    const msgRepo = new InMemoryMessageRepository();
    const convRepo = new InMemoryConversationRepository();
    const userRepo = new InMemoryUserRepository();
    const storyRepo = new InMemoryStoryRepository();
    const media = new MediaService(configStub(false), mediaRepo, msgRepo, convRepo, userRepo, storyRepo);
    const convs = new ConversationsService(convRepo, msgRepo, userRepo, media);
    const conv = await convs.create('u1', ConversationType.GROUP, ['u2'], 'Team');
    const msgs = new MessagesService(msgRepo, new InMemoryOfflineQueueStore(), convs, undefined, undefined, undefined, undefined, undefined, media);
    return { mediaRepo, msgRepo, convRepo, userRepo, storyRepo, media, convs, conv, msgs };
  }

  it('send rejects unready / foreign / missing assets with 400 and accepts a ready owned asset', async () => {
    const { mediaRepo, conv, msgs } = await setup();
    const pending = await mediaRepo.create({ s3Key: 'u1/p.png', ownerId: 'u1', mimeType: 'image/png', fileName: 'p.png', fileSizeBytes: 10, mediaType: 'image' });
    const foreign = await mediaRepo.create({ s3Key: 'u2/f.png', ownerId: 'u2', mimeType: 'image/png', fileName: 'f.png', fileSizeBytes: 10, mediaType: 'image' });
    await mediaRepo.markReady(foreign.id);
    await expect(msgs.send(conv.id, 'u1', MessageType.IMAGE, undefined, pending.id)).rejects.toThrow(/must exist, be ready/);
    await expect(msgs.send(conv.id, 'u1', MessageType.IMAGE, undefined, foreign.id)).rejects.toThrow(/must exist, be ready/);
    await expect(msgs.send(conv.id, 'u1', MessageType.VIDEO, undefined, 'no-such')).rejects.toThrow(/must exist, be ready/);
    const ready = await mediaRepo.create({ s3Key: 'u1/ok.png', ownerId: 'u1', mimeType: 'image/png', fileName: 'ok.png', fileSizeBytes: 10, mediaType: 'image' });
    await mediaRepo.markReady(ready.id);
    const sent = await msgs.send(conv.id, 'u1', MessageType.IMAGE, undefined, ready.id);
    expect(sent.mediaId).toBe(ready.id);
  });

  it('mediaUrl is null (never faked) when S3 is unconfigured, and absent on text messages', async () => {
    const { mediaRepo, conv, msgs } = await setup();
    const ready = await mediaRepo.create({ s3Key: 'u1/ok2.png', ownerId: 'u1', mimeType: 'image/png', fileName: 'ok2.png', fileSizeBytes: 10, mediaType: 'image' });
    await mediaRepo.markReady(ready.id);
    const sent = await msgs.send(conv.id, 'u1', MessageType.IMAGE, undefined, ready.id);
    expect(sent.mediaUrl).toBeNull();
    const text = await msgs.send(conv.id, 'u1', MessageType.TEXT, 'hi');
    expect(text.mediaUrl).toBeUndefined();
    const listed = await msgs.list(conv.id, 50, 'u2');
    expect(listed.find((m) => m.id === sent.id)?.mediaUrl).toBeNull();
  });

  it('downloadUrl: stranger 404s before any config error; owner gets the honest S3 error', async () => {
    const { mediaRepo, media } = await setup();
    const asset = await mediaRepo.create({ s3Key: 'u1/dl.png', ownerId: 'u1', mimeType: 'image/png', fileName: 'dl.png', fileSizeBytes: 10, mediaType: 'image' });
    await mediaRepo.markReady(asset.id);
    await expect(media.downloadUrl('no-such', 'u1')).rejects.toThrow(/not found/i);
    await expect(media.downloadUrl(asset.id, 'stranger')).rejects.toThrow(/not found/i);
    await expect(media.downloadUrl(asset.id, 'u1')).rejects.toThrow(/S3 storage is not configured/);
  });

  it('downloadUrl with dummy S3 keys returns a real locally-signed URL containing the key', async () => {
    const mediaRepo = new InMemoryMediaRepository();
    const media = new MediaService(configStub(true), mediaRepo);
    const asset = await mediaRepo.create({ s3Key: 'u1/signed.png', ownerId: 'u1', mimeType: 'image/png', fileName: 'signed.png', fileSizeBytes: 10, mediaType: 'image' });
    await mediaRepo.markReady(asset.id);
    const out = await media.downloadUrl(asset.id, 'u1');
    expect(out.expiresInSeconds).toBe(900);
    expect(out.url).toContain('u1/signed.png');
    expect(out.url).toContain('X-Amz-Signature=');
  });

  it('avatar references resolve only with S3, and are never leaked raw', async () => {
    const { mediaRepo, userRepo, media } = await setup();
    const asset = await mediaRepo.create({ s3Key: 'u1/av.png', ownerId: 'u1', mimeType: 'image/png', fileName: 'av.png', fileSizeBytes: 10, mediaType: 'image' });
    await mediaRepo.markReady(asset.id);
    const u = await userRepo.create({ email: 'a@x.test', displayName: 'A' });
    await userRepo.updateProfile(u.id, { avatarUrl: MediaService.avatarRefFor(asset.id) });
    // Without S3 the reference cannot resolve: undefined (omitted), never the raw `media:` marker.
    expect(await media.resolveAvatarUrl(`media:${asset.id}`)).toBeUndefined();
    expect(MediaService.parseAvatarRef(`media:${asset.id}`)).toBe(asset.id);
    expect(MediaService.parseAvatarRef('https://cdn.example/a.png')).toBeUndefined();
    expect(await media.resolveAvatarUrl('https://cdn.example/a.png')).toBe('https://cdn.example/a.png');
  });
});
