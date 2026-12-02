import { BadRequestException, ForbiddenException, Inject, Injectable, NotFoundException } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { S3Client, PutObjectCommand } from '@aws-sdk/client-s3';
import { getSignedUrl } from '@aws-sdk/s3-request-presigner';
import { v4 as uuid } from 'uuid';
import { MEDIA_REPOSITORY, MediaRepository } from '../database/repositories';
const ALLOWED = ['image/jpeg', 'image/png', 'image/webp', 'video/mp4', 'audio/ogg', 'audio/mpeg', 'application/pdf', 'application/octet-stream'];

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
  private readonly client: S3Client | null;
  private readonly bucket: string;
  constructor(
    private readonly config: ConfigService,
    @Inject(MEDIA_REPOSITORY) private readonly media: MediaRepository,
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
  findAssetById(id: string): Promise<MediaAsset | undefined> { return this.media.findById(id); }
  listMyUploads(ownerId: string): Promise<MediaAsset[]> { return this.media.listByOwner(ownerId); }
  markAssetReady(id: string): Promise<MediaAsset | undefined> { return this.media.markReady(id); }
  /**
   * Upload-complete callback: the client calls this after a successful
   * PUT to the presigned URL. The asset must belong to the caller
   * (403 otherwise) and must exist (404 otherwise). Completing an
   * already-ready asset is idempotent. A failed/deleted asset cannot
   * be completed — the client must start a new presign.
   */
  async completeUpload(id: string, ownerId: string): Promise<MediaAsset> {
    const asset = await this.media.findById(id);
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
