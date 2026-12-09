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
 *      never used as the image reference — it is returned only as
 *      `sourceUrl` (traceability) and logged, so a wrong image can
 *      be traced back to the exact upstream request.
 *   5. Record the generation (only on success — a failed generation
 *      consumes no quota) and return `{ mediaId, mediaUrl,
 *      sourceUrl }`, where `mediaUrl` is a 15-minute presigned GET
 *      URL for preview. The app sends the image into a chat as a
 *      NORMAL image message (POST /conversations/:id/messages with
 *      `type: "image"` and this `mediaId`), so it renders, forwards
 *      and views like any image.
 *
 * Seed (wrong-image investigation, 2026-12-09): Ibrahim asked for "a
 * cat playing with a ball of wool" and got a person in pink. The
 * backend used to send the prompt verbatim with NO seed, so
 * Pollinations could answer a stale/cached image for that prompt
 * (its anonymous tier caches by prompt URL). Every generation now
 * carries a fresh random `seed` in the Pollinations URL, so each
 * request generates a new image instead of re-serving a cached one.
 * The seed + full upstream URL are logged per generation and the
 * URL is returned as `sourceUrl` for tracing.
 *
 * Safety: prompts come only from the requesting user's request body —
 * no prompt content is ever taken from other messages, AI replies or
 * stored data.
 */
import { Inject, Injectable, Logger } from '@nestjs/common';
import { randomInt } from 'node:crypto';
import { MediaService } from '../media/media.service';
import { fetchWithTimeout, readErrorBody } from './providers/sse.util';

/** Max images one user may generate per UTC calendar day. */
export const IMAGE_GENERATION_DAILY_LIMIT = 10;
/** Pollinations fetch timeout (the model can take tens of seconds). */
export const IMAGE_GENERATION_TIMEOUT_MS = 60_000;
/**
 * One automatic retry, rate-limit rejections only (diagnosed 2026-12-09).
 *
 * The anonymous tier answers 402 "Free limit reached: 1 image every
 * 45 seconds per IP" and 503 "Classic API is at its limit right now.
 * Retry after 10s" when its shared-IP budget is spent — on Render's
 * shared egress IP that budget is spent by other tenants, so a first
 * attempt can fail through no fault of the user. Ibrahim's Dec-8
 * report ("the image didn't arrive, then arrived very late") matches
 * exactly this: he had to retry by hand. A single retry after the
 * provider's own "Retry after" delay (capped at 10 s) turns that
 * into a success without the user noticing — but the retry only runs
 * when the first attempt failed FAST, and the second attempt's
 * timeout is cut so the whole call still fits the client's 70 s
 * receive timeout. A slow failure is never retried: re-running a
 * 50 s generation would only make the user wait longer. If the retry
 * also fails, the honest provider error is returned unchanged.
 */
export const IMAGE_GENERATION_MAX_ATTEMPTS = 2;
/** Longest automatic wait before the retry (provider asks for ≤10 s). */
export const IMAGE_GENERATION_RETRY_DELAY_MS = 10_000;
/** Whole-call wall budget: first attempt + wait + retry (client allows 70 s). */
export const IMAGE_GENERATION_TOTAL_BUDGET_MS = 60_000;
/** Shortest retry worth attempting (a shorter window cannot finish). */
export const IMAGE_GENERATION_MIN_RETRY_TIMEOUT_MS = 5_000;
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

/** Statuses worth one retry: the provider's own rate/capacity limits. */
function isRetryableProviderStatus(status: number): boolean {
  return status === 402 || status === 429 || status === 503;
}

/**
 * "Retry after 10s" / "Retry after 41s" from a provider error body,
 * in ms, capped at IMAGE_GENERATION_RETRY_DELAY_MS. No hint → the cap.
 */
export function retryDelayFromErrorBody(detail: string): number {
  const match = /retry after (\d+)\s*s/i.exec(detail);
  if (!match) return IMAGE_GENERATION_RETRY_DELAY_MS;
  return Math.min(Number(match[1]) * 1000, IMAGE_GENERATION_RETRY_DELAY_MS);
}

function sleep(ms: number): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, ms));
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
  private readonly logger = new Logger(ImageGenerationService.name);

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
  async generate(
    userId: string,
    prompt: unknown,
    size: unknown,
  ): Promise<{ mediaId: string; mediaUrl: string; sourceUrl: string }> {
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
    // A fresh random seed per generation: Pollinations caches by
    // prompt URL, so a seedless repeat of the same prompt can be
    // answered with a stale/cached image (2026-12-09: a cat prompt
    // came back as a person in pink). The seed is drawn once per
    // generation — the automatic retry re-uses the same URL/seed.
    const seed = randomInt(0, 2 ** 31);
    const url =
      `https://image.pollinations.ai/prompt/${encodeURIComponent(cleanPrompt)}` +
      `?model=flux&width=${width}&height=${height}&nologo=true&seed=${seed}`;

    // One retry on the provider's rate/capacity rejections (402/429/
    // 503) — see IMAGE_GENERATION_MAX_ATTEMPTS. Any other failure
    // (timeout, network, non-image body) fails immediately, as before.
    const startedAt = Date.now();
    let res: Response | undefined;
    let lastDetail = '';
    for (let attempt = 1; attempt <= IMAGE_GENERATION_MAX_ATTEMPTS; attempt++) {
      const elapsedMs = Date.now() - startedAt;
      const attemptTimeout = Math.max(
        IMAGE_GENERATION_TOTAL_BUDGET_MS - elapsedMs,
        IMAGE_GENERATION_MIN_RETRY_TIMEOUT_MS,
      );
      try {
        res = await fetchWithTimeout(url, {}, attemptTimeout);
      } catch (err) {
        if (err instanceof Error && err.name === 'AbortError') {
          throw new ImageProviderError('Image generation timed out (60s). Please try again.');
        }
        throw new ImageProviderError('Image generation failed: could not reach the image service. Please try again.');
      }
      if (res.ok) break;
      lastDetail = await readErrorBody(res);
      const retryable = isRetryableProviderStatus(res.status) && attempt < IMAGE_GENERATION_MAX_ATTEMPTS;
      if (!retryable) break;
      const delayMs = retryDelayFromErrorBody(lastDetail);
      const remainingMs = IMAGE_GENERATION_TOTAL_BUDGET_MS - (Date.now() - startedAt) - delayMs;
      // A slow first failure leaves no room for a useful retry: fail
      // now instead of pushing the user past the client's 70 s limit.
      if (remainingMs < IMAGE_GENERATION_MIN_RETRY_TIMEOUT_MS) break;
      await sleep(delayMs);
    }
    if (!res || !res.ok) {
      // Pollinations' anonymous tier answers 503 "Classic API is at
      // its limit right now. Retry after 10s" when saturated — pass
      // that through honestly instead of inventing an image.
      const hint = lastDetail.includes('Retry after') ? ' The provider says to retry after a few seconds.' : '';
      throw new ImageProviderError(
        `Image generation is temporarily unavailable (provider returned ${res?.status}).${hint} Please try again.`,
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
    // Traceability for wrong-image reports: the exact upstream URL
    // (public — no keys) + the seed that produced this image.
    this.logger.log(`image generated mediaId=${asset.id} seed=${seed} sourceUrl=${url}`);
    return { mediaId: asset.id, mediaUrl, sourceUrl: url };
  }
}
