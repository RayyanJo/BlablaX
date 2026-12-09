import { TranscriptionDailyCapExceededError, TranscriptionService, WHISPER_MODEL } from './transcription.service';
import { ProviderKeyMissingError } from '../providers/provider.interface';

describe('TranscriptionService (mocked fetch — no live calls, no keys)', () => {
  const OLD_ENV = process.env;

  beforeEach(() => {
    jest.resetModules();
    process.env = { ...OLD_ENV, AI_TRANSCRIBE_DAILY_LIMIT: '10' };
  });

  afterEach(() => {
    process.env = OLD_ENV;
    jest.restoreAllMocks();
  });

  function mockWhisperFetch(text = 'مرحبا كيف حالك', language = 'ar', duration = 3.5) {
    return jest.spyOn(globalThis, 'fetch').mockResolvedValue(
      new Response(JSON.stringify({ text, language, duration }), {
        status: 200,
        headers: { 'Content-Type': 'application/json' },
      }),
    );
  }

  function mockWhisperVerboseFetch(
    text: string,
    segments: Array<{ avg_logprob: number; start: number; end: number }>,
  ) {
    return jest.spyOn(globalThis, 'fetch').mockResolvedValue(
      new Response(JSON.stringify({ text, language: 'ar', duration: 4.8, segments }), {
        status: 200,
        headers: { 'Content-Type': 'application/json' },
      }),
    );
  }

  it('refuses without GROQ_API_KEY and never returns a fake transcript', async () => {
    delete process.env.GROQ_API_KEY;
    const service = new TranscriptionService();
    await expect(
      service.transcribe({
        userId: 'u1',
        audio: Buffer.from('fake-audio'),
        filename: 'note.m4a',
        mimeType: 'audio/m4a',
      }),
    ).rejects.toBeInstanceOf(ProviderKeyMissingError);
  });

  it('transcribes via Groq Whisper and returns the dialect tag', async () => {
    process.env.GROQ_API_KEY = 'test-key-never-a-real-key';
    const fetchSpy = mockWhisperFetch('أهلا وسهلا', 'ar');
    const service = new TranscriptionService();
    const result = await service.transcribe({
      userId: 'u1',
      audio: Buffer.from('fake-audio-bytes'),
      filename: 'note.m4a',
      mimeType: 'audio/m4a',
      languageId: 'ar-JO',
    });
    expect(result.text).toBe('أهلا وسهلا');
    expect(result.convertedToMsa).toBe(false);
    expect(result.requestedLocale).toBe('ar-JO');
    expect(result.detectedLanguage).toBe('ar');
    expect(result.model).toBe(WHISPER_MODEL);

    // The dialect tag is metadata: Whisper itself got the base language.
    const form = fetchSpy.mock.calls[0][1]!.body as FormData;
    expect(form.get('model')).toBe(WHISPER_MODEL);
    expect(form.get('language')).toBe('ar');
    // verbose_json: plain `json` cannot tell a hallucination on
    // non-speech from a real transcript (diagnosed 2026-12-09).
    expect(form.get('response_format')).toBe('verbose_json');
    expect((fetchSpy.mock.calls[0][0] as string)).toContain('/audio/transcriptions');
  });

  it('flags a low-confidence transcript instead of presenting hallucination as fact', async () => {
    process.env.GROQ_API_KEY = 'test-key-never-a-real-key';
    // Calibrated 2026-12-09 on the local tiny model: Ibrahim's rumble
    // recordings scored −0.89 / −1.15 / −1.38, a clean Arabic control
    // −0.56. The threshold (−0.75) sits between them.
    mockWhisperVerboseFetch('إدار جميطال عطالة ماني بحق عرف', [
      { avg_logprob: -1.38, start: 0, end: 4.8 },
    ]);
    const service = new TranscriptionService();
    const result = await service.transcribe({
      userId: 'u1',
      audio: Buffer.from('fake-audio-bytes'),
      filename: 'note.m4a',
      mimeType: 'audio/m4a',
      languageId: 'ar-JO',
    });
    // The text is still returned (never hidden) — but flagged, so the
    // client warns instead of showing invented words as what was said.
    expect(result.text).toBe('إدار جميطال عطالة ماني بحق عرف');
    expect(result.lowConfidence).toBe(true);
  });

  it('does not flag a confident transcript', async () => {
    process.env.GROQ_API_KEY = 'test-key-never-a-real-key';
    mockWhisperVerboseFetch('مرحبا كيف حالك', [{ avg_logprob: -0.4, start: 0, end: 3.5 }]);
    const service = new TranscriptionService();
    const result = await service.transcribe({
      userId: 'u1',
      audio: Buffer.from('fake-audio-bytes'),
      filename: 'note.m4a',
      mimeType: 'audio/m4a',
      languageId: 'ar-JO',
    });
    expect(result.text).toBe('مرحبا كيف حالك');
    expect(result.lowConfidence).toBe(false);
  });

  it('does not flag when the provider returns no segments (fails open)', async () => {
    process.env.GROQ_API_KEY = 'test-key-never-a-real-key';
    mockWhisperFetch('مرحبا كيف حالك', 'ar');
    const service = new TranscriptionService();
    const result = await service.transcribe({
      userId: 'u1',
      audio: Buffer.from('fake-audio-bytes'),
      filename: 'note.m4a',
      mimeType: 'audio/m4a',
      languageId: 'ar-JO',
    });
    expect(result.lowConfidence).toBe(false);
  });

  it('weights segment confidence by duration', async () => {
    process.env.GROQ_API_KEY = 'test-key-never-a-real-key';
    // 0.5 s of confident speech + 4.5 s of guessing: the weighted
    // mean (−1.06) is below the threshold even though one segment is fine.
    mockWhisperVerboseFetch('مرحبا', [
      { avg_logprob: -0.2, start: 0, end: 0.5 },
      { avg_logprob: -1.15, start: 0.5, end: 5 },
    ]);
    const service = new TranscriptionService();
    const result = await service.transcribe({
      userId: 'u1',
      audio: Buffer.from('fake-audio-bytes'),
      filename: 'note.m4a',
      mimeType: 'audio/m4a',
      languageId: 'ar-JO',
    });
    expect(result.lowConfidence).toBe(true);
  });

  it('omits the language field for auto-detect', async () => {
    process.env.GROQ_API_KEY = 'test-key-never-a-real-key';
    const fetchSpy = mockWhisperFetch('Hello there', 'en');
    const service = new TranscriptionService();
    await service.transcribe({
      userId: 'u1',
      audio: Buffer.from('fake-audio-bytes'),
      filename: 'note.m4a',
      mimeType: 'audio/m4a',
      languageId: 'auto',
    });
    const form = fetchSpy.mock.calls[0][1]!.body as FormData;
    expect(form.get('language')).toBeNull();
  });

  it('converts to MSA through the gateway and labels it, keeping the original', async () => {
    process.env.GROQ_API_KEY = 'test-key-never-a-real-key';
    mockWhisperFetch('شو أخبارك؟', 'ar');
    const gateway = {
      chatFreeTier: jest.fn().mockResolvedValue({ content: 'كيف حالك؟' }),
    } as never;
    const service = new TranscriptionService(gateway as never);
    const result = await service.transcribe({
      userId: 'u1',
      audio: Buffer.from('fake-audio-bytes'),
      filename: 'note.m4a',
      mimeType: 'audio/m4a',
      languageId: 'ar-JO',
      outputStyle: 'msa',
    });
    expect(result.convertedToMsa).toBe(true);
    expect(result.text).toBe('كيف حالك؟');
    expect(result.originalText).toBe('شو أخبارك؟');
    expect(result.convertedLabel).toMatch(/Modern Standard Arabic/);
  });

  it('keeps the verbatim transcript when MSA conversion fails', async () => {
    process.env.GROQ_API_KEY = 'test-key-never-a-real-key';
    mockWhisperFetch('شو أخبارك؟', 'ar');
    const gateway = {
      chatFreeTier: jest.fn().mockRejectedValue(new Error('gateway down')),
    } as never;
    const service = new TranscriptionService(gateway as never);
    const result = await service.transcribe({
      userId: 'u1',
      audio: Buffer.from('fake-audio-bytes'),
      filename: 'note.m4a',
      mimeType: 'audio/m4a',
      languageId: 'ar-JO',
      outputStyle: 'msa',
    });
    expect(result.convertedToMsa).toBe(false);
    expect(result.text).toBe('شو أخبارك؟');
  });

  it('enforces the per-user daily cap with an honest Arabic message naming the limit', async () => {
    process.env.GROQ_API_KEY = 'test-key-never-a-real-key';
    process.env.AI_TRANSCRIBE_DAILY_LIMIT = '1';
    mockWhisperFetch('hi', 'en');
    const service = new TranscriptionService();
    await service.transcribe({
      userId: 'u-cap',
      audio: Buffer.from('a'),
      filename: 'n.m4a',
      mimeType: 'audio/m4a',
    });
    let thrown: unknown;
    try {
      await service.transcribe({
        userId: 'u-cap',
        audio: Buffer.from('a'),
        filename: 'n.m4a',
        mimeType: 'audio/m4a',
      });
    } catch (err) {
      thrown = err;
    }
    expect(thrown).toBeInstanceOf(TranscriptionDailyCapExceededError);
    expect((thrown as Error).message).toMatch(/الحد اليومي للنسخ الصوتي \(1\/1/);
    expect((thrown as TranscriptionDailyCapExceededError).limit).toBe(1);
    expect((thrown as TranscriptionDailyCapExceededError).used).toBe(1);
    expect((thrown as TranscriptionDailyCapExceededError).remaining).toBe(0);
    expect((thrown as TranscriptionDailyCapExceededError).status).toBe(429);
  });

  it('rejects empty and oversized audio', async () => {
    process.env.GROQ_API_KEY = 'test-key-never-a-real-key';
    const service = new TranscriptionService();
    await expect(
      service.transcribe({ userId: 'u1', audio: Buffer.alloc(0), filename: 'n.m4a', mimeType: 'audio/m4a' }),
    ).rejects.toThrow(/No audio/);
    await expect(
      service.transcribe({ userId: 'u1', audio: Buffer.alloc(26 * 1024 * 1024), filename: 'n.m4a', mimeType: 'audio/m4a' }),
    ).rejects.toThrow(/too large/);
  });
});
