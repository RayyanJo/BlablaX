/**
 * ImageGenerationService spec (Round 1, item 15): free AI image
 * generation via the Pollinations anonymous tier.
 *
 * - Prompt validation (empty / too long / bad size) — no provider call.
 * - Daily quota enforcement (10/day/user) — the count is mocked by
 *   seeding the in-memory store; the provider fetch is never called
 *   when the quota is hit.
 * - Pollinations failure paths (503, timeout, non-image body) — honest
 *   ImageProviderError, nothing stored, no quota consumed.
 * - Success path — bytes go through MediaService.storeBytes (the B2
 *   media flow) and the generation is recorded exactly once.
 *
 * No live Pollinations, S3 or Postgres is used: `global.fetch` is
 * stubbed and MediaService is a mock.
 */
import { Logger } from '@nestjs/common';
import {
  ImageGenerationService,
  ImagePromptInvalidError,
  ImageProviderError,
  ImageQuotaExceededError,
  InMemoryImageGenerationStore,
  IMAGE_GENERATION_DAILY_LIMIT,
  retryDelayFromErrorBody,
} from './image-generation.service';
import type { MediaService, MediaAsset } from '../media/media.service';

const JPEG_BYTES = Buffer.from([0xff, 0xd8, 0xff, 0xe0, 0x00, 0x10, 0x4a, 0x46, 0x49, 0x46, 0x00, 0x01]);

function jpegResponse(): Response {
  return new Response(JPEG_BYTES, { status: 200, headers: { 'content-type': 'image/jpeg' } });
}

function fakeAsset(): MediaAsset {
  return {
    id: 'media-123', s3Key: 'user/2026-12-08/uuid-ai-generated-image.jpg', ownerId: 'user-1',
    mediaType: 'image', mimeType: 'image/jpeg', fileName: 'ai-generated-image.jpg',
    fileSizeBytes: JPEG_BYTES.length, isE2eeEncrypted: false, status: 'ready',
    createdAt: new Date(), updatedAt: new Date(),
  };
}

describe('ImageGenerationService', () => {
  let store: InMemoryImageGenerationStore;
  let media: { storeBytes: jest.Mock; presignedGetUrl: jest.Mock };
  let service: ImageGenerationService;
  let fetchSpy: jest.SpyInstance;

  beforeEach(() => {
    store = new InMemoryImageGenerationStore();
    media = {
      storeBytes: jest.fn().mockResolvedValue(fakeAsset()),
      presignedGetUrl: jest.fn().mockResolvedValue('https://b2.example/presigned.jpg?x=1'),
    };
    service = new ImageGenerationService(media as unknown as MediaService, store);
    fetchSpy = jest.spyOn(globalThis, 'fetch');
  });

  afterEach(() => {
    fetchSpy.mockRestore();
  });

  it('rejects an empty prompt without calling the provider', async () => {
    await expect(service.generate('user-1', '   ', undefined)).rejects.toBeInstanceOf(ImagePromptInvalidError);
    expect(fetchSpy).not.toHaveBeenCalled();
    expect(media.storeBytes).not.toHaveBeenCalled();
  });

  it('rejects a non-string prompt', async () => {
    await expect(service.generate('user-1', 42, undefined)).rejects.toBeInstanceOf(ImagePromptInvalidError);
    expect(fetchSpy).not.toHaveBeenCalled();
  });

  it('rejects a prompt over 1000 chars', async () => {
    await expect(service.generate('user-1', 'x'.repeat(1001), undefined)).rejects.toBeInstanceOf(ImagePromptInvalidError);
    expect(fetchSpy).not.toHaveBeenCalled();
  });

  it('rejects an unknown size', async () => {
    await expect(service.generate('user-1', 'a cat', '999x999')).rejects.toBeInstanceOf(ImagePromptInvalidError);
    expect(fetchSpy).not.toHaveBeenCalled();
  });

  it('enforces the 10/day quota and never calls the provider when hit', async () => {
    for (let i = 0; i < IMAGE_GENERATION_DAILY_LIMIT; i++) {
      await store.record('user-1', `media-${i}`);
    }
    await expect(service.generate('user-1', 'a cat', undefined)).rejects.toBeInstanceOf(ImageQuotaExceededError);
    await expect(service.generate('user-1', 'a cat', undefined)).rejects.toThrow(/Daily image generation limit reached \(10\/10/);
    expect(fetchSpy).not.toHaveBeenCalled();
    expect(media.storeBytes).not.toHaveBeenCalled();
  });

  it('counts quota per user (another user is unaffected)', async () => {
    for (let i = 0; i < IMAGE_GENERATION_DAILY_LIMIT; i++) {
      await store.record('user-1', `media-${i}`);
    }
    fetchSpy.mockResolvedValue(jpegResponse());
    const out = await service.generate('user-2', 'a cat', undefined);
    expect(out.mediaId).toBe('media-123');
    expect(fetchSpy).toHaveBeenCalledTimes(1);
  });

  it('retries once on Pollinations 503, then returns the honest error and consumes no quota', async () => {
    jest.useFakeTimers();
    try {
      fetchSpy.mockResolvedValue(
        new Response(JSON.stringify({ status: 503, error: { message: 'The Classic API is at its limit right now. Retry after 10s' } }), {
          status: 503,
          headers: { 'content-type': 'application/json' },
        }),
      );
      const promise = service.generate('user-1', 'a cat', undefined);
      // Attach the handler BEFORE advancing timers: the rejection
      // happens while the retry delay elapses, and a rejection with
      // no handler attached yet fails the test as "unhandled" even
      // when it is caught afterwards.
      let caught: unknown;
      const handled = promise.then(
        () => undefined,
        (err: unknown) => {
          caught = err;
        },
      );
      // The retry waits out the provider's "Retry after 10s" delay.
      await jest.advanceTimersByTimeAsync(10_000);
      await handled;
      expect(caught).toBeInstanceOf(ImageProviderError);
      expect((caught as Error).message).toMatch(/temporarily unavailable \(provider returned 503\)/);
      expect(fetchSpy).toHaveBeenCalledTimes(2);
      expect(media.storeBytes).not.toHaveBeenCalled();
      expect(await service.countToday('user-1')).toBe(0);
    } finally {
      jest.useRealTimers();
    }
  });

  it('retries once on 503 and succeeds when the provider recovers', async () => {
    jest.useFakeTimers();
    try {
      fetchSpy
        .mockResolvedValueOnce(
          new Response(JSON.stringify({ status: 503, error: { message: 'The Classic API is at its limit right now. Retry after 10s' } }), {
            status: 503,
            headers: { 'content-type': 'application/json' },
          }),
        )
        .mockResolvedValueOnce(jpegResponse());
      const promise = service.generate('user-1', 'a cat', undefined);
      await jest.advanceTimersByTimeAsync(10_000);
      const out = await promise;
      expect(out).toEqual(expect.objectContaining({
        mediaId: 'media-123',
        mediaUrl: 'https://b2.example/presigned.jpg?x=1',
      }));
      expect(out.sourceUrl).toContain('https://image.pollinations.ai/prompt/a%20cat');
      // The retry re-uses the same generation URL (same seed).
      expect(fetchSpy.mock.calls[0][0]).toBe(fetchSpy.mock.calls[1][0]);
      expect(fetchSpy).toHaveBeenCalledTimes(2);
      expect(await service.countToday('user-1')).toBe(1);
    } finally {
      jest.useRealTimers();
    }
  });

  it('caps a long "Retry after" at 10s (402 with "Retry after 41s")', async () => {
    jest.useFakeTimers();
    try {
      fetchSpy
        .mockResolvedValueOnce(
          new Response(JSON.stringify({ status: 402, error: { message: 'Free limit reached: 1 image every 45 seconds per IP. Retry after 41s' } }), {
            status: 402,
            headers: { 'content-type': 'application/json' },
          }),
        )
        .mockResolvedValueOnce(jpegResponse());
      const promise = service.generate('user-1', 'a cat', undefined);
      // Only 10 s pass before the retry — a 41 s wait would push the
      // user past the client's 70 s receive timeout.
      await jest.advanceTimersByTimeAsync(10_000);
      const out = await promise;
      expect(out.mediaId).toBe('media-123');
      expect(fetchSpy).toHaveBeenCalledTimes(2);
    } finally {
      jest.useRealTimers();
    }
  });

  it('does not retry a non-image 200 body', async () => {
    fetchSpy.mockResolvedValue(
      new Response('not an image', { status: 200, headers: { 'content-type': 'text/html' } }),
    );
    await expect(service.generate('user-1', 'a cat', undefined)).rejects.toBeInstanceOf(ImageProviderError);
    expect(fetchSpy).toHaveBeenCalledTimes(1);
    expect(media.storeBytes).not.toHaveBeenCalled();
  });

  it('parses the provider retry delay from the error body', () => {
    expect(retryDelayFromErrorBody('Retry after 3s')).toBe(3000);
    expect(retryDelayFromErrorBody('The Classic API is at its limit right now. Retry after 10s')).toBe(10_000);
    expect(retryDelayFromErrorBody('Retry after 41s')).toBe(10_000);
    expect(retryDelayFromErrorBody('something else entirely')).toBe(10_000);
  });

  it('returns an honest provider error on timeout', async () => {
    const abortError = new Error('The operation was aborted.');
    abortError.name = 'AbortError';
    fetchSpy.mockRejectedValue(abortError);
    await expect(service.generate('user-1', 'a cat', undefined)).rejects.toThrow(/timed out/);
    expect(media.storeBytes).not.toHaveBeenCalled();
    expect(await service.countToday('user-1')).toBe(0);
  });

  it('returns an honest provider error when the provider answers non-image content', async () => {
    fetchSpy.mockResolvedValue(
      new Response('not an image', { status: 200, headers: { 'content-type': 'text/html' } }),
    );
    await expect(service.generate('user-1', 'a cat', undefined)).rejects.toBeInstanceOf(ImageProviderError);
    expect(media.storeBytes).not.toHaveBeenCalled();
  });

  it('stores the bytes via the B2 media flow and records the generation once', async () => {
    fetchSpy.mockResolvedValue(jpegResponse());
    const out = await service.generate('user-1', 'a blue dolphin', '768x1152');
    expect(out).toEqual(expect.objectContaining({
      mediaId: 'media-123',
      mediaUrl: 'https://b2.example/presigned.jpg?x=1',
    }));
    expect(out.sourceUrl).toBe(String(fetchSpy.mock.calls[0][0]));
    // Pollinations URL: prompt url-encoded, flux model, portrait dims, nologo.
    const calledUrl = String(fetchSpy.mock.calls[0][0]);
    expect(calledUrl).toContain('https://image.pollinations.ai/prompt/a%20blue%20dolphin');
    expect(calledUrl).toContain('model=flux');
    expect(calledUrl).toContain('width=768');
    expect(calledUrl).toContain('height=1152');
    expect(calledUrl).toContain('nologo=true');
    // Same B2 flow as uploads: bytes + jpeg mime, then a presigned GET.
    expect(media.storeBytes).toHaveBeenCalledTimes(1);
    const storeArgs = media.storeBytes.mock.calls[0];
    expect(storeArgs[0]).toBe('user-1');
    expect(Buffer.compare(storeArgs[1] as Buffer, JPEG_BYTES)).toBe(0);
    expect(storeArgs[2]).toBe('image/jpeg');
    expect(media.presignedGetUrl).toHaveBeenCalledTimes(1);
    expect(await service.countToday('user-1')).toBe(1);
  });

  it('defaults to 1024x1024 when no size is given', async () => {
    fetchSpy.mockResolvedValue(jpegResponse());
    await service.generate('user-1', 'a cat', undefined);
    expect(String(fetchSpy.mock.calls[0][0])).toContain('width=1024&height=1024');
  });

  // Wrong-image investigation (2026-12-09): Ibrahim asked for "a cat
  // playing with a ball of wool" and got a person in pink — nothing
  // like a cat. The backend sent the prompt verbatim with NO seed, so
  // Pollinations could serve a stale/cached image for that prompt.
  // Every generation must therefore carry its own random seed (a
  // fresh image, never a cached repeat), and the exact upstream URL
  // must be logged + returned so a wrong image can be traced.
  function seedOf(url: string): string | null {
    return new URL(url).searchParams.get('seed');
  }

  it('uses a different random seed on every generation', async () => {
    fetchSpy.mockImplementation(() => jpegResponse());
    await service.generate('user-1', 'a cat playing with a ball of wool', undefined);
    await service.generate('user-1', 'a cat playing with a ball of wool', undefined);
    expect(fetchSpy).toHaveBeenCalledTimes(2);
    const seed1 = seedOf(String(fetchSpy.mock.calls[0][0]));
    const seed2 = seedOf(String(fetchSpy.mock.calls[1][0]));
    expect(seed1).toMatch(/^\d+$/);
    expect(seed2).toMatch(/^\d+$/);
    expect(seed1).not.toBe(seed2);
  });

  it('keeps model=flux, nologo=true and the encoded prompt alongside the seed', async () => {
    fetchSpy.mockResolvedValue(jpegResponse());
    await service.generate('user-1', 'a cat playing with a ball of wool', undefined);
    const calledUrl = String(fetchSpy.mock.calls[0][0]);
    expect(calledUrl).toContain('https://image.pollinations.ai/prompt/a%20cat%20playing%20with%20a%20ball%20of%20wool');
    expect(calledUrl).toContain('model=flux');
    expect(calledUrl).toContain('nologo=true');
    expect(seedOf(calledUrl)).toMatch(/^\d+$/);
  });

  it('returns the exact Pollinations URL used as sourceUrl', async () => {
    fetchSpy.mockResolvedValue(jpegResponse());
    const out = await service.generate('user-1', 'a cat playing with a ball of wool', undefined);
    const calledUrl = String(fetchSpy.mock.calls[0][0]);
    expect(out.sourceUrl).toBe(calledUrl);
    expect(out.mediaId).toBe('media-123');
  });

  it('logs the generation with mediaId, seed and full source URL', async () => {
    const logSpy = jest.spyOn(Logger.prototype, 'log').mockImplementation(() => undefined);
    try {
      fetchSpy.mockResolvedValue(jpegResponse());
      const out = await service.generate('user-1', 'a cat playing with a ball of wool', undefined);
      const calledUrl = String(fetchSpy.mock.calls[0][0]);
      const seed = seedOf(calledUrl);
      const logged = logSpy.mock.calls.map((c) => String(c[0])).join('\n');
      expect(logged).toContain('media-123');
      expect(logged).toContain(String(seed));
      expect(logged).toContain(calledUrl);
      expect(logged).toContain(String(out.sourceUrl));
    } finally {
      logSpy.mockRestore();
    }
  });
});
