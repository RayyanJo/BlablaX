/**
 * BlablaX — voice-message transcription (Groq Whisper).
 *
 * Council proposal 3 (debate 2026-12-02): transcribe voice notes, with
 * dialect-aware language selection and an optional "convert to MSA"
 * output style.
 *
 * Pipeline (prerequisite order, per the debate): recording + playback
 * come first (Flutter: `record` + `just_audio` — see
 * `mobile/lib/features/chat/`), then this endpoint, then the MSA
 * conversion option.
 *
 * Provider: Groq `whisper-large-v3-turbo` via the OpenAI-compatible
 * audio endpoint (`/openai/v1/audio/transcriptions`, multipart upload).
 * This is a *research-based* model id (Groq docs); unlike the chat
 * models it has NOT been verified with a live call from this sandbox.
 * If Groq renames the model, only WHISPER_MODEL below changes.
 *
 * Honest limits:
 *   - No key → a clear 502 naming GROQ_API_KEY. Never a fake transcript.
 *   - Per-user daily cap (env AI_TRANSCRIBE_DAILY_LIMIT, default 100),
 *     in-memory, lost on restart — same honesty as the other free-tier
 *     caps in this codebase. Raised from 20 on 2026-12-09: Ibrahim hit
 *     the 20/day cap in normal use. The cap is OUR OWN backend default,
 *     not Groq's limit (Groq Whisper's free tier allows far more).
 *   - The dialect tag is a hint, not a model switch: Whisper gets the
 *     base ISO language (`ar` / `en`); see transcription-locales.ts.
 *   - MSA conversion is an optional post-step through the AI gateway
 *     (same Groq key). Converted text is ALWAYS labelled and the
 *     verbatim transcript is preserved alongside it — converted text is
 *     never presented as what was said.
 *   - Audio is sent to Groq for transcription. There is no on-device
 *     Whisper in this build (the council's "local Whisper" preference is
 *     documented as a future option in COUNCIL_PROPOSALS_IMPLEMENTATION.md).
 */
import { Injectable, Optional } from '@nestjs/common';
import { AiGatewayService } from '../ai-gateway.service';
import { ProviderKeyMissingError, ProviderRequestError } from '../providers/provider.interface';
import { fetchWithTimeout, readErrorBody } from '../providers/sse.util';
import { resolveTranscriptionLocale, type TranscriptionLocale } from './transcription-locales';

export const WHISPER_MODEL = 'whisper-large-v3-turbo';
export const WHISPER_BASE_URL = 'https://api.groq.com/openai/v1';
export const TRANSCRIBE_MAX_AUDIO_BYTES = 25 * 1024 * 1024; // Groq audio limit
export const TRANSCRIBE_DAILY_LIMIT_DEFAULT = 100;

export type TranscriptOutputStyle = 'verbatim' | 'msa';

export interface TranscribeInput {
  userId: string;
  plan?: string;
  audio: Buffer;
  filename: string;
  mimeType: string;
  /** Locale id from transcription-locales.ts (unknown → auto-detect). */
  languageId?: string;
  outputStyle?: TranscriptOutputStyle;
}

export interface TranscriptionResult {
  /** The text to display. Verbatim unless convertedToMsa is true. */
  text: string;
  /** The verbatim Whisper transcript; present when convertedToMsa is true. */
  originalText?: string;
  /** True only when `text` is the MSA conversion, not the verbatim transcript. */
  convertedToMsa: boolean;
  /** Shown next to converted text so it is never mistaken for verbatim. */
  convertedLabel?: string;
  /** BCP-47 tag the user picked ('' for auto-detect). */
  requestedLocale: string;
  /** Language Whisper reported, when it reports one. */
  detectedLanguage?: string;
  model: string;
  /** Seconds of audio transcribed (Groq `duration`), when reported. */
  durationSeconds?: number;
  /**
   * True when Whisper's own confidence says this transcript is
   * unreliable — hallucination on non-speech, not a real transcript.
   * The text is still returned (never hidden), but the client must
   * show it with a warning instead of presenting it as what was said.
   * See LOW_CONFIDENCE_AVG_LOGPROB.
   */
  lowConfidence?: boolean;
}

/**
 * Hallucination guard (diagnosed 2026-12-09, see below).
 *
 * Three of Ibrahim's voice notes (Test group, 2026-12-08) transcribed
 * to garbage on Groq whisper-large-v3-turbo AND on a local Whisper
 * tiny control — auto-detect even hallucinated Icelandic/Japanese/
 * Korean — while a clean Arabic control sample transcribed
 * word-perfect through the same endpoint. The stored files are valid
 * AAC-LC 16 kHz mono m4a; spectral analysis shows why: the loud
 * bursts are 55–98% sub-200 Hz energy with only 1–20% in the
 * 300–3400 Hz speech band (real speech dominates that band), i.e. the
 * mic captured low-frequency handling rumble, not intelligible speech.
 * No server change can recover words that were never recorded — but
 * Whisper *does* know it is guessing: its per-segment `avg_logprob`
 * is far lower on the rumble than on real speech. Calibrated on the
 * local tiny model (forced `ar`): rumble notes −0.89 / −1.15 / −1.38,
 * clean control −0.56. The threshold sits between them; a false
 * positive only adds a warning label (the text is still shown), while
 * a false negative presents invented words as fact. The threshold was
 * calibrated on tiny, not on large-v3-turbo — re-validate it against
 * live verbose_json output if the flag fires too often or too rarely.
 */
export const LOW_CONFIDENCE_AVG_LOGPROB = -0.75;

export class TranscriptionDailyCapExceededError extends Error {
  readonly status = 429;
  /** The daily limit, how many were used, and how many remain (0 at throw time). */
  readonly limit: number;
  readonly used: number;
  readonly remaining: number;
  constructor(limit: number, used: number) {
    // Honest Arabic message (2026-12-09: Ibrahim hit the old 20/day
    // cap and only saw a generic "daily limit finished"): it names
    // the daily limit and the count used, so the user knows exactly
    // where they stand instead of guessing.
    super(`وصلت إلى الحد اليومي للنسخ الصوتي (${used}/${limit} رسالة صوتية اليوم). حاول مجدداً غداً.`);
    this.name = 'TranscriptionDailyCapExceededError';
    this.limit = limit;
    this.used = used;
    this.remaining = Math.max(limit - used, 0);
  }
}

function transcribeDailyLimit(): number {
  const raw = Number(process.env.AI_TRANSCRIBE_DAILY_LIMIT ?? TRANSCRIBE_DAILY_LIMIT_DEFAULT);
  return Number.isFinite(raw) && raw > 0 ? Math.floor(raw) : TRANSCRIBE_DAILY_LIMIT_DEFAULT;
}

/**
 * Hallucination guard: duration-weighted mean of the segments'
 * `avg_logprob` below LOW_CONFIDENCE_AVG_LOGPROB means Whisper was
 * guessing (typical for rumble / silence / non-speech). Missing or
 * malformed segments fail OPEN — no flag — so a provider that stops
 * returning them degrades to the old behaviour instead of flagging
 * every transcript.
 */
export function isLowConfidenceTranscript(
  segments?: Array<{ avg_logprob?: number; start?: number; end?: number }>,
): boolean {
  if (!segments || segments.length === 0) return false;
  let weighted = 0;
  let totalDuration = 0;
  for (const seg of segments) {
    if (typeof seg.avg_logprob !== 'number' || !Number.isFinite(seg.avg_logprob)) return false;
    const start = typeof seg.start === 'number' ? seg.start : 0;
    const end = typeof seg.end === 'number' ? seg.end : start;
    const duration = Math.max(end - start, 0);
    weighted += seg.avg_logprob * duration;
    totalDuration += duration;
  }
  if (totalDuration <= 0) return false;
  return weighted / totalDuration < LOW_CONFIDENCE_AVG_LOGPROB;
}

@Injectable()
export class TranscriptionService {
  /** Per-user per-UTC-day counts. In-memory: lost on restart. */
  private readonly dailyCounts = new Map<string, { day: string; count: number }>();

  constructor(@Optional() private readonly gateway?: AiGatewayService) {}

  private checkDailyCap(userId: string): void {
    const today = new Date().toISOString().slice(0, 10);
    const limit = transcribeDailyLimit();
    const entry = this.dailyCounts.get(userId);
    const used = entry && entry.day === today ? entry.count : 0;
    if (used >= limit) throw new TranscriptionDailyCapExceededError(limit, used);
    this.dailyCounts.set(userId, { day: today, count: used + 1 });
  }

  async transcribe(input: TranscribeInput): Promise<TranscriptionResult> {
    if (!input.audio || input.audio.length === 0) {
      throw new Error('No audio provided for transcription.');
    }
    if (input.audio.length > TRANSCRIBE_MAX_AUDIO_BYTES) {
      throw new Error('Audio file is too large for transcription (max 25 MB).');
    }
    const apiKey = process.env.GROQ_API_KEY;
    if (!apiKey) throw new ProviderKeyMissingError('groq', 'GROQ_API_KEY');
    this.checkDailyCap(input.userId);

    const locale: TranscriptionLocale = resolveTranscriptionLocale(input.languageId);
    const form = new FormData();
    form.append(
      'file',
      // Uint8Array (not Buffer) so the BlobPart types line up under
      // ts-jest's DOM lib; the bytes are identical.
      new Blob([Uint8Array.from(input.audio)], { type: input.mimeType || 'audio/m4a' }),
      input.filename || 'voice-note.m4a',
    );
    form.append('model', WHISPER_MODEL);
    // verbose_json: the plain `json` format returns only text, so a
    // hallucination on non-speech looks exactly like a real transcript.
    // verbose_json adds per-segment `avg_logprob`, which is how the
    // low-confidence guard below tells them apart. `text`, `language`
    // and `duration` are still present, so older clients are unaffected.
    form.append('response_format', 'verbose_json');
    if (locale.whisperLanguage) form.append('language', locale.whisperLanguage);

    const res = await fetchWithTimeout(
      `${WHISPER_BASE_URL}/audio/transcriptions`,
      {
        method: 'POST',
        headers: { Authorization: `Bearer ${apiKey}` },
        body: form,
      },
      120_000,
    );
    if (!res.ok) {
      throw new ProviderRequestError(
        `Groq Whisper transcription failed (HTTP ${res.status}): ${await readErrorBody(res)}`,
        res.status,
      );
    }
    const data = (await res.json()) as {
      text?: string;
      language?: string;
      duration?: number;
      segments?: Array<{ avg_logprob?: number; start?: number; end?: number }>;
    };
    const verbatim = (data.text ?? '').trim();
    const result: TranscriptionResult = {
      text: verbatim,
      convertedToMsa: false,
      requestedLocale: locale.bcp47,
      detectedLanguage: data.language,
      model: WHISPER_MODEL,
      durationSeconds: data.duration,
      lowConfidence: isLowConfidenceTranscript(data.segments),
    };

    const style: TranscriptOutputStyle = input.outputStyle ?? 'verbatim';
    if (style === 'msa' && verbatim && (data.language ?? locale.whisperLanguage) === 'ar') {
      const converted = await this.convertToMsa(verbatim, input.userId, input.plan);
      if (converted) {
        result.originalText = verbatim;
        result.text = converted;
        result.convertedToMsa = true;
        result.convertedLabel = 'Converted to Modern Standard Arabic — original dialect text kept below';
      }
      // If conversion fails, fall through with the verbatim transcript
      // and convertedToMsa=false: a missing conversion must never lose
      // the transcript itself.
    }
    return result;
  }

  /**
   * Convert a spoken-Arabic transcript to Modern Standard Arabic via the
   * free-tier gateway. Returns null on any failure (caller keeps the
   * verbatim text). Never throws for a conversion failure.
   */
  private async convertToMsa(text: string, userId: string, plan?: string): Promise<string | null> {
    if (!this.gateway) return null;
    try {
      const response = await this.gateway.chatFreeTier(
        {
          model: 'openai/gpt-oss-120b',
          messages: [
            {
              role: 'system',
              content:
                'Convert the following spoken Arabic transcript to Modern Standard Arabic (MSA). ' +
                'Keep the meaning and every fact exactly; change only dialect words, grammar and ' +
                'colloquial phrasing into standard Arabic. Do not add, remove or summarise anything. ' +
                'Reply with the converted text only, no explanation.',
            },
            { role: 'user', content: text },
          ],
          maxTokens: 1000,
        },
        { userId, plan },
        { startModel: 'openai/gpt-oss-120b' },
      );
      const converted = response.content?.trim() ?? '';
      return converted || null;
    } catch {
      return null;
    }
  }
}
