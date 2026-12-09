import { BadRequestException, ForbiddenException, Inject, Injectable, NotFoundException, Optional } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { S3Client, GetObjectCommand, PutObjectCommand } from '@aws-sdk/client-s3';
import { getSignedUrl } from '@aws-sdk/s3-request-presigner';
import { v4 as uuid } from 'uuid';
import { CONVERSATION_REPOSITORY, ConversationRepository, MEDIA_REPOSITORY, MediaRepository, MESSAGE_REPOSITORY, MessageRepository, STORY_REPOSITORY, StoryRepository, USER_REPOSITORY, UserRepository } from '../database/repositories';
const ALLOWED = ['image/jpeg', 'image/png', 'image/webp', 'video/mp4', 'audio/ogg', 'audio/mpeg', 'audio/mp4', 'application/pdf', 'application/octet-stream'];
/** Canonical UUID shape (v1–v5). Pg throws a 500 on a non-UUID id sent to a uuid column, so ids from the client are validated against this first — 404 (lookup paths) or 400 (the ready+owned gate) instead (reliability round, items 8a + 8c). */
const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
/** Presigned download URLs (GET /media/:id/url, message/story/avatar enrichment) live 15 minutes. */
export const MEDIA_URL_TTL_SECONDS = 900;

export type MediaType = 'image' | 'video' | 'audio' | 'file' | 'sticker';
export type MediaStatus = 'uploading' | 'ready' | 'processing' | 'failed' | 'deleted';
/** Metadata for one object stored in S3. The DB never holds file bytes (DATABASE_SCHEMA.md §9.13; table `media_assets`, migrations/001_init.sql). */
export interface MediaAsset {
  id: string; s3Key: string; s3Etag?: string; ownerId: string; mediaType: MediaType; mimeType: string;
  fileName?: string; fileSizeBytes: number; widthPx?: number; heightPx?: number; durationMs?: number;
  thumbnailS3Key?: string; isE2eeEncrypted: boolean; status: MediaStatus;
  deletedAt?: Date; createdAt: Date; updatedAt: Date;
}
/** Link between a message and a media asset (DATABASE_SCHEMA.md §9.14; table `attachments`). */
export interface Attachment { id: string; messageId: string; mediaAssetId: string; position: number; caption?: string; createdAt: Date; }

/** MIME type -> `media_assets.media_type` enum. Unknown types fall back to `file`. */
export function mimeToMediaType(contentType: string): MediaType {
  if (contentType.startsWith('image/')) return 'image';
  if (contentType.startsWith('video/')) return 'video';
  if (contentType.startsWith('audio/')) return 'audio';
  return 'file';
}

/**
 * Media upload: validates type/size, records the asset metadata (status
 * `uploading`) in the injected MediaRepository, then returns a real S3
 * presigned PUT URL when S3 credentials are configured; otherwise throws a
 * clear config error (never a fake signed URL). Metadata is Postgres
 * (`media_assets`) when DATABASE_URL is set, otherwise the clearly-labelled
 * in-memory fallback (lost on restart). If the metadata write fails the
 * presign fails too — no upload URL is handed out for an untracked object.
 */
@Injectable()
export class MediaService {
  /**
   * How a media-backed avatar is stored in `users.avatar_url` /
   * `conversations.avatar_url`: the literal string `media:<assetId>`.
   * A plain https URL is stored as-is (PATCH /users/me keeps working);
   * the `media:` marker is what tells serialization to resolve the
   * reference into a fresh presigned GET URL instead of returning the
   * marker itself (a marker is never a usable URL for clients).
   */
  static readonly AVATAR_MEDIA_PREFIX = 'media:';
  static avatarRefFor(assetId: string): string { return `${MediaService.AVATAR_MEDIA_PREFIX}${assetId}`; }
  /** The asset id when `value` is a `media:<id>` avatar reference, else undefined. */
  static parseAvatarRef(value?: string): string | undefined {
    if (!value || !value.startsWith(MediaService.AVATAR_MEDIA_PREFIX)) return undefined;
    const id = value.slice(MediaService.AVATAR_MEDIA_PREFIX.length);
    return id ? id : undefined;
  }
  static isAvatarMediaRef(value?: string): boolean { return MediaService.parseAvatarRef(value) !== undefined; }

  private readonly client: S3Client | null;
  private readonly bucket: string;
  constructor(
    private readonly config: ConfigService,
    @Inject(MEDIA_REPOSITORY) private readonly media: MediaRepository,
    // Optional: only needed for the GET /media/:id/url authorization
    // matrix (message attachment / story / avatar references). Unit
    // contexts that construct this service with just a media repository
    // keep working — those checks simply find nothing.
    @Optional() @Inject(MESSAGE_REPOSITORY) private readonly messages?: MessageRepository,
    @Optional() @Inject(CONVERSATION_REPOSITORY) private readonly conversations?: ConversationRepository,
    @Optional() @Inject(USER_REPOSITORY) private readonly users?: UserRepository,
    @Optional() @Inject(STORY_REPOSITORY) private readonly stories?: StoryRepository,
  ) {
    const key = config.get('s3.accessKey'); const secret = config.get('s3.secretKey');
    this.bucket = config.get('s3.bucket') || 'blablax-media';
    this.client = key && secret ? new S3Client({ region: config.get('s3.region'), endpoint: config.get('s3.endpoint'), credentials: { accessKeyId: key, secretAccessKey: secret }, forcePathStyle: config.get('s3.forcePathStyle') }) : null;
  }
  validate(contentType: string, sizeBytes: number) {
    if (!ALLOWED.includes(contentType)) throw new BadRequestException(`Unsupported content type: ${contentType}`);
    if (sizeBytes > 100 * 1024 * 1024) throw new BadRequestException('File too large (max 100 MB)');
  }
  async presign(filename: string, contentType: string, sizeBytes: number, ownerId: string) {
    this.validate(contentType, sizeBytes);
    if (!this.client) throw new BadRequestException('S3 storage is not configured (set S3_ACCESS_KEY / S3_SECRET_KEY)');
    const key = `${ownerId}/${new Date().toISOString().slice(0, 10)}/${uuid()}-${filename.replace(/[^a-zA-Z0-9._-]/g, '_')}`;
    const asset = await this.media.create({ s3Key: key, ownerId, mimeType: contentType, fileName: filename, fileSizeBytes: sizeBytes, mediaType: mimeToMediaType(contentType) });
    const url = await getSignedUrl(this.client, new PutObjectCommand({ Bucket: this.bucket, Key: key, ContentType: contentType }), { expiresIn: 900 });
    // `mediaId` is the asset id (used by POST /media/:id/complete); the
    // S3 object key is returned separately as `s3Key`.
    return { mediaId: asset.id, s3Key: key, uploadUrl: url, expiresInSeconds: 900, bucket: this.bucket };
  }
  findAssetByS3Key(s3Key: string): Promise<MediaAsset | undefined> { return this.media.findByS3Key(s3Key); }
  /**
   * Lookup by id. A malformed (non-UUID) id can never be an asset —
   * undefined here (callers turn it into their 404 / 400) instead of
   * letting Pg throw a 500 on the uuid column.
   */
  findAssetById(id: string): Promise<MediaAsset | undefined> {
    if (!UUID_RE.test(id)) return Promise.resolve(undefined);
    return this.media.findById(id);
  }
  listMyUploads(ownerId: string): Promise<MediaAsset[]> { return this.media.listByOwner(ownerId); }
  markAssetReady(id: string): Promise<MediaAsset | undefined> { return this.media.markReady(id); }
  /**
   * Server-side upload of bytes the backend itself fetched (AI image
   * generation, Round 1 item 15): the SAME S3 path / bucket /
   * metadata row as the presign flow — create the asset (status
   * `uploading`), PUT the bytes with PutObjectCommand, then mark it
   * `ready`. A failed PUT marks the asset `failed` and throws, so a
   * `ready` asset never points at a missing object. S3 unconfigured
   * is the same plain config error as presign. No parallel storage
   * path: the B2 media asset is the only permanent reference.
   */
  async storeBytes(ownerId: string, bytes: Buffer, contentType: string, fileName: string): Promise<MediaAsset> {
    this.validate(contentType, bytes.length);
    if (!this.client) throw new BadRequestException('S3 storage is not configured (set S3_ACCESS_KEY / S3_SECRET_KEY)');
    const key = `${ownerId}/${new Date().toISOString().slice(0, 10)}/${uuid()}-${fileName.replace(/[^a-zA-Z0-9._-]/g, '_')}`;
    const asset = await this.media.create({ s3Key: key, ownerId, mimeType: contentType, fileName, fileSizeBytes: bytes.length, mediaType: mimeToMediaType(contentType) });
    try {
      await this.client.send(new PutObjectCommand({ Bucket: this.bucket, Key: key, Body: bytes, ContentType: contentType }));
    } catch {
      await this.media.markFailed(asset.id).catch(() => undefined);
      throw new BadRequestException('Media upload to storage failed');
    }
    const ready = await this.media.markReady(asset.id);
    if (!ready) throw new BadRequestException('Media upload to storage failed');
    return ready;
  }
  /**
   * A fresh presigned GET URL for a ready asset, or null when S3 is not
   * configured (never a fake URL — callers render `mediaUrl: null` in
   * that case). Signing is local (HMAC), so this needs no network.
   */
  async presignedGetUrl(asset: MediaAsset, expiresInSeconds = MEDIA_URL_TTL_SECONDS): Promise<string | null> {
    if (!this.client) return null;
    return getSignedUrl(this.client, new GetObjectCommand({ Bucket: this.bucket, Key: asset.s3Key }), { expiresIn: expiresInSeconds });
  }
  /**
   * Shared media-asset gate for send / stories / avatars: the asset must
   * exist, be `ready`, and belong to the caller — else a single 400
   * (one error for all three, so nothing is leaked about which failed).
   */
  async requireReadyOwnedAsset(mediaId: string, ownerId: string): Promise<MediaAsset> {
    const asset = await this.findAssetById(mediaId);
    if (!asset || asset.status !== 'ready' || asset.ownerId !== ownerId) {
      throw new BadRequestException('Media asset must exist, be ready, and belong to the sender');
    }
    return asset;
  }
  /**
   * Presigned download URL — GET /media/:id/url. Fail closed with the
   * SAME 404 whether the asset does not exist, is not ready yet, or the
   * caller may not see it (never leak existence). Allowed when the
   * caller owns the asset, OR it is attached to a message in a
   * conversation they participate in, OR it is their own story media,
   * OR it is referenced as an avatar (any user's or group's — avatars
   * are public to any authenticated user). S3 unconfigured is a plain
   * config error (400, same wording as presign).
   */
  async downloadUrl(id: string, callerId: string): Promise<{ url: string; expiresInSeconds: number }> {
    const asset = await this.findAssetById(id);
    if (!asset || asset.status !== 'ready') throw new NotFoundException('Media asset not found');
    if (!(await this.canAccessAsset(asset, callerId))) throw new NotFoundException('Media asset not found');
    if (!this.client) throw new BadRequestException('S3 storage is not configured (set S3_ACCESS_KEY / S3_SECRET_KEY)');
    const url = await this.presignedGetUrl(asset);
    if (!url) throw new BadRequestException('S3 storage is not configured (set S3_ACCESS_KEY / S3_SECRET_KEY)');
    return { url, expiresInSeconds: MEDIA_URL_TTL_SECONDS };
  }
  private async canAccessAsset(asset: MediaAsset, callerId: string): Promise<boolean> {
    if (asset.ownerId === callerId) return true;
    // Avatar reference (own or another user's / group's): avatars are
    // viewable by any authenticated user. Each lookup is best-effort —
    // an unwired repository simply cannot grant access this way.
    if (this.users && (await this.users.findByAvatarMediaId(asset.id).catch(() => undefined))) return true;
    if (this.conversations && (await this.conversations.findByAvatarMediaId(asset.id).catch(() => undefined))) return true;
    // The caller's own story media.
    if (this.stories) {
      const story = await this.stories.findByMediaAssetId(asset.id).catch(() => undefined);
      if (story && story.userId === callerId) return true;
    }
    // Attached to a message in a conversation the caller participates in.
    if (this.messages && this.conversations) {
      const message = await this.messages.findByMediaId(asset.id).catch(() => undefined);
      if (message && (await this.conversations.isParticipant(message.conversationId, callerId).catch(() => false))) return true;
    }
    return false;
  }
  /**
   * Resolve a stored avatar value to a usable URL string: plain https
   * URLs pass through; a `media:<id>` reference becomes a fresh
   * presigned GET URL; an unresolvable reference (missing / unready
   * asset, S3 unconfigured) resolves to undefined so callers omit the
   * field instead of leaking the internal `media:` marker.
   */
  async resolveAvatarUrl(stored?: string): Promise<string | undefined> {
    if (!stored) return undefined;
    const ref = MediaService.parseAvatarRef(stored);
    if (!ref) return stored;
    const asset = await this.findAssetById(ref).catch(() => undefined);
    if (!asset || asset.status !== 'ready') return undefined;
    return (await this.presignedGetUrl(asset)) ?? undefined;
  }
  /**
   * Upload-complete callback: the client calls this after a successful
   * PUT to the presigned URL. The asset must belong to the caller
   * (403 otherwise) and must exist (404 otherwise). Completing an
   * already-ready asset is idempotent. A failed/deleted asset cannot
   * be completed — the client must start a new presign.
   */
  async completeUpload(id: string, ownerId: string): Promise<MediaAsset> {
    const asset = await this.findAssetById(id);
    if (!asset) throw new NotFoundException('Media asset not found');
    if (asset.ownerId !== ownerId) throw new ForbiddenException('This media asset belongs to another user');
    if (asset.status === 'ready') return asset;
    if (asset.status === 'failed' || asset.status === 'deleted') {
      throw new BadRequestException(`Cannot complete an asset with status "${asset.status}"`);
    }
    const ready = await this.media.markReady(id);
    if (!ready) throw new NotFoundException('Media asset not found');
    return ready;
  }
}
