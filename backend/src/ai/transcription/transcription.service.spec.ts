import { TranscriptionService, WHISPER_MODEL } from './transcription.service';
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
    expect(form.get('response_format')).toBe('json');
    expect((fetchSpy.mock.calls[0][0] as string)).toContain('/audio/transcriptions');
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

  it('enforces the per-user daily cap', async () => {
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
    await expect(
      service.transcribe({
        userId: 'u-cap',
        audio: Buffer.from('a'),
        filename: 'n.m4a',
        mimeType: 'audio/m4a',
      }),
    ).rejects.toThrow(/Daily transcription limit/);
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
