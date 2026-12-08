/**
 * BlablaX — free AI image generation (Round 1, approved item 15).
 *
 * Provider: Pollinations anonymous tier — `GET
 * https://image.pollinations.ai/prompt/{prompt}?model=flux` needs NO
 * API key and NO signup (verified live 2026-12-08: HTTP 200 JPEG).
 * The anonymous tier is capacity-limited (~1 request/15s) and
 * intermittently answers 503 "Classic API is at its limit" — that is
 * surfaced to the caller as an honest 502, never papered over with a
 * fake image, a placeholder, or a cached picture.
 *
 * Flow (all server-side; the client never talks to Pollinations):
 *   1. Validate the prompt (user-supplied only, 1..1000 chars) + size.
 *   2. Enforce the per-user daily quota: 10 images per UTC calendar
 *      day, counted from the `ai_usage`-style table
 *      `ai_image_generations` (migration 009) — Postgres when
 *      DATABASE_URL is set, in-memory otherwise. Quota hit = 429.
 *   3. Fetch the image from Pollinations (60 s timeout).
 *   4. Store the bytes through the EXISTING B2 media flow
 *      (MediaService.storeBytes — same S3 bucket, key scheme and
 *      `media_assets` row as the presign/complete flow). The B2
 *      mediaId is the permanent reference; the Pollinations URL is
 *      never stored or returned as one.
 *   5. Record the generation (only on success — a failed generation
 *      consumes no quota) and return `{ mediaId, mediaUrl }`, where
 *      `mediaUrl` is a 15-minute presigned GET URL for preview. The
 *      app sends the image into a chat as a NORMAL image message
 *      (POST /conversations/:id/messages with `type: "image"` and
 *      this `mediaId`), so it renders, forwards and views like any
 *      image.
 *
 * Safety: prompts come only from the requesting user's request body —
 * no prompt content is ever taken from other messages, AI replies or
 * stored data.
 */
import { Inject, Injectable } from '@nestjs/common';
import { MediaService } from '../media/media.service';
import { fetchWithTimeout, readErrorBody } from './providers/sse.util';

/** Max images one user may generate per UTC calendar day. */
export const IMAGE_GENERATION_DAILY_LIMIT = 10;
/** Pollinations fetch timeout (the model can take tens of seconds). */
export const IMAGE_GENERATION_TIMEOUT_MS = 60_000;
/** Prompt length cap (chars, after trimming). */
export const IMAGE_GENERATION_MAX_PROMPT_CHARS = 1000;

export type ImageSizeKey = '1024x1024' | '768x1152' | '1152x768';

/** `size` key -> Pollinations width/height (portrait is 768 wide). */
export const IMAGE_SIZES: Record<ImageSizeKey, { width: number; height: number }> = {
  '1024x1024': { width: 1024, height: 1024 },
  '768x1152': { width: 768, height: 1152 },
  '1152x768': { width: 1152, height: 768 },
};

/** Prompt / size failed validation (controller maps to 400). */
export class ImagePromptInvalidError extends Error {}
/** Daily quota exhausted (controller maps to 429). */
export class ImageQuotaExceededError extends Error {}
/** Pollinations failed / timed out / returned no image, or storage failed (controller maps to 502). */
export class ImageProviderError extends Error {}

export interface ImageGenerationRecord {
  id: string;
  userId: string;
  mediaAssetId: string;
  createdAt: Date;
}

/** Quota counting + recording. Same split as UsageStore: Postgres in production, in-memory in dev/tests. */
export interface ImageGenerationStore {
  /** Generations by this user at/after `from`. */
  countSince(userId: string, from: Date): Promise<number>;
  record(userId: string, mediaAssetId: string): Promise<ImageGenerationRecord>;
}

/** Development / test store. Data is lost on restart. */
export class InMemoryImageGenerationStore implements ImageGenerationStore {
  private readonly records: ImageGenerationRecord[] = [];

  async countSince(userId: string, from: Date): Promise<number> {
    return this.records.filter((r) => r.userId === userId && r.createdAt >= from).length;
  }

  async record(userId: string, mediaAssetId: string): Promise<ImageGenerationRecord> {
    const saved: ImageGenerationRecord = {
      id: `imggen_${Date.now()}_${Math.random().toString(36).slice(2, 8)}`,
      userId,
      mediaAssetId,
      createdAt: new Date(),
    };
    this.records.push(saved);
    return saved;
  }
}

export const IMAGE_GENERATION_STORE = 'IMAGE_GENERATION_STORE';

/** UTC start of the current calendar day — the quota window. */
export function startOfUtcDay(now = new Date()): Date {
  return new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate()));
}

@Injectable()
export class ImageGenerationService {
  constructor(
    private readonly media: MediaService,
    @Inject(IMAGE_GENERATION_STORE) private readonly store: ImageGenerationStore,
  ) {}

  /** Images this user has generated today (UTC day). */
  async countToday(userId: string): Promise<number> {
    return this.store.countSince(userId, startOfUtcDay());
  }

  /**
   * Generate one image for `userId`. Validates, quota-checks, fetches
   * from Pollinations, stores via the B2 media flow, records the
   * generation and returns the media reference. Throws
   * ImagePromptInvalidError (400), ImageQuotaExceededError (429) or
   * ImageProviderError (502) — never a fake image.
   */
  async generate(userId: string, prompt: unknown, size: unknown): Promise<{ mediaId: string; mediaUrl: string }> {
    const cleanPrompt = typeof prompt === 'string' ? prompt.trim() : '';
    if (!cleanPrompt) throw new ImagePromptInvalidError('A prompt is required to generate an image.');
    if (cleanPrompt.length > IMAGE_GENERATION_MAX_PROMPT_CHARS) {
      throw new ImagePromptInvalidError(`Prompt is too long (max ${IMAGE_GENERATION_MAX_PROMPT_CHARS} characters).`);
    }
    let sizeKey: ImageSizeKey = '1024x1024';
    if (size !== undefined && size !== null) {
      if (typeof size !== 'string' || !(size in IMAGE_SIZES)) {
        throw new ImagePromptInvalidError('size must be one of "1024x1024", "768x1152" or "1152x768".');
      }
      sizeKey = size as ImageSizeKey;
    }

    const used = await this.countToday(userId);
    if (used >= IMAGE_GENERATION_DAILY_LIMIT) {
      throw new ImageQuotaExceededError(
        `Daily image generation limit reached (${used}/${IMAGE_GENERATION_DAILY_LIMIT} images used today). Try again tomorrow.`,
      );
    }

    const { width, height } = IMAGE_SIZES[sizeKey];
    const url =
      `https://image.pollinations.ai/prompt/${encodeURIComponent(cleanPrompt)}` +
      `?model=flux&width=${width}&height=${height}&nologo=true`;

    let res: Response;
    try {
      res = await fetchWithTimeout(url, {}, IMAGE_GENERATION_TIMEOUT_MS);
    } catch (err) {
      if (err instanceof Error && err.name === 'AbortError') {
        throw new ImageProviderError('Image generation timed out (60s). Please try again.');
      }
      throw new ImageProviderError('Image generation failed: could not reach the image service. Please try again.');
    }
    if (!res.ok) {
      const detail = await readErrorBody(res);
      // Pollinations' anonymous tier answers 503 "Classic API is at
      // its limit right now. Retry after 10s" when saturated — pass
      // that through honestly instead of inventing an image.
      const hint = detail.includes('Retry after') ? ' The provider says to retry after a few seconds.' : '';
      throw new ImageProviderError(
        `Image generation is temporarily unavailable (provider returned ${res.status}).${hint} Please try again.`,
      );
    }
    const contentType = (res.headers.get('content-type') ?? '').split(';')[0].trim();
    if (!contentType.startsWith('image/')) {
      throw new ImageProviderError('Image generation failed: the provider did not return an image. Please try again.');
    }
    const bytes = Buffer.from(await res.arrayBuffer());
    if (bytes.length === 0) {
      throw new ImageProviderError('Image generation failed: the provider returned an empty image. Please try again.');
    }

    const asset = await this.media.storeBytes(userId, bytes, contentType, 'ai-generated-image.jpg');
    const mediaUrl = await this.media.presignedGetUrl(asset);
    if (!mediaUrl) throw new ImageProviderError('Image storage is not configured.');
    // Only a stored image consumes quota: a failure above leaves the
    // count untouched, so the user can retry.
    await this.store.record(userId, asset.id);
    return { mediaId: asset.id, mediaUrl };
  }
}
