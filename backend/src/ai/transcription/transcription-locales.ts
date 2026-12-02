/**
 * BlablaX — transcription locale / dialect registry.
 *
 * Council proposal 3 (debate 2026-12-02) plus Ibrahim's requirement:
 * voice transcription must understand Arabic DIALECTS (colloquial, per
 * country) and BRITISH English.
 *
 * Honest limits — read before relying on this list:
 *   - Whisper has ONE Arabic model, not one model per dialect. The
 *     `bcp47` tag is stored as metadata (shown on the transcript, used
 *     for the UI picker) and the `whisperLanguage` hint sent to the
 *     provider is the ISO 639-1 base language (`ar` for every Arabic
 *     dialect, `en` for both English variants). Whisper transcribes
 *     whatever dialect is spoken; it does not switch models per tag.
 *   - Per-dialect accuracy varies. Modern Standard Arabic and
 *     Levantine/Egyptian/Gulf speech are handled well; Maghrebi
 *     (Morocco/Algeria/Tunisia) and deep local dialects are the hardest
 *     and will have more errors. The `accuracyNote` on each entry says
 *     so plainly instead of hiding it.
 *   - The same list exists in the Flutter client
 *     (`mobile/lib/features/ai/data/transcription_locales.dart`).
 *     Keep the two in sync — the ids are the contract between client
 *     and server (`POST /ai/transcribe` takes `language` = an id here).
 */
export type TranscriptionLocaleGroup = 'auto' | 'arabic' | 'english';

export interface TranscriptionLocale {
  /** Stable id used by the API and the Flutter picker. */
  id: string;
  /** English label shown in the picker. */
  label: string;
  /** Arabic label shown in the picker. */
  labelAr: string;
  /** BCP-47 tag, e.g. ar-JO. Shown on transcripts; a hint, not a model. */
  bcp47: string;
  /** ISO 639-1 language sent to Whisper; '' means "omit, auto-detect". */
  whisperLanguage: string;
  group: TranscriptionLocaleGroup;
  /** Country/region the dialect belongs to (Arabic entries). */
  country?: string;
  /** Plain-language accuracy expectation for this dialect. */
  accuracyNote: string;
}

export const TRANSCRIPTION_LOCALES: TranscriptionLocale[] = [
  {
    id: 'auto',
    label: 'Auto-detect',
    labelAr: 'اكتشاف تلقائي',
    bcp47: '',
    whisperLanguage: '',
    group: 'auto',
    accuracyNote: 'Whisper detects the language itself. Use when unsure.',
  },
  {
    id: 'ar',
    label: 'Arabic — Modern Standard (MSA)',
    labelAr: 'العربية — الفصحى',
    bcp47: 'ar',
    whisperLanguage: 'ar',
    group: 'arabic',
    accuracyNote: 'Best accuracy of all Arabic variants.',
  },
  // Levantine (الشامية)
  { id: 'ar-JO', label: 'Arabic — Levantine (Jordan)', labelAr: 'العربية — شامية (الأردن)', bcp47: 'ar-JO', whisperLanguage: 'ar', group: 'arabic', country: 'Jordan', accuracyNote: 'Well handled; close to MSA in structure.' },
  { id: 'ar-PS', label: 'Arabic — Levantine (Palestine)', labelAr: 'العربية — شامية (فلسطين)', bcp47: 'ar-PS', whisperLanguage: 'ar', group: 'arabic', country: 'Palestine', accuracyNote: 'Well handled; close to MSA in structure.' },
  { id: 'ar-SY', label: 'Arabic — Levantine (Syria)', labelAr: 'العربية — شامية (سوريا)', bcp47: 'ar-SY', whisperLanguage: 'ar', group: 'arabic', country: 'Syria', accuracyNote: 'Well handled; close to MSA in structure.' },
  { id: 'ar-LB', label: 'Arabic — Levantine (Lebanon)', labelAr: 'العربية — شامية (لبنان)', bcp47: 'ar-LB', whisperLanguage: 'ar', group: 'arabic', country: 'Lebanon', accuracyNote: 'Well handled; close to MSA in structure.' },
  // Egyptian (المصرية)
  { id: 'ar-EG', label: 'Arabic — Egyptian', labelAr: 'العربية — مصرية', bcp47: 'ar-EG', whisperLanguage: 'ar', group: 'arabic', country: 'Egypt', accuracyNote: 'Well handled; the most widely represented dialect in training data.' },
  // Gulf (الخليجية)
  { id: 'ar-SA', label: 'Arabic — Gulf (Saudi Arabia)', labelAr: 'العربية — خليجية (السعودية)', bcp47: 'ar-SA', whisperLanguage: 'ar', group: 'arabic', country: 'Saudi Arabia', accuracyNote: 'Well handled.' },
  { id: 'ar-AE', label: 'Arabic — Gulf (UAE)', labelAr: 'العربية — خليجية (الإمارات)', bcp47: 'ar-AE', whisperLanguage: 'ar', group: 'arabic', country: 'United Arab Emirates', accuracyNote: 'Well handled.' },
  { id: 'ar-KW', label: 'Arabic — Gulf (Kuwait)', labelAr: 'العربية — خليجية (الكويت)', bcp47: 'ar-KW', whisperLanguage: 'ar', group: 'arabic', country: 'Kuwait', accuracyNote: 'Well handled.' },
  { id: 'ar-QA', label: 'Arabic — Gulf (Qatar)', labelAr: 'العربية — خليجية (قطر)', bcp47: 'ar-QA', whisperLanguage: 'ar', group: 'arabic', country: 'Qatar', accuracyNote: 'Well handled.' },
  { id: 'ar-BH', label: 'Arabic — Gulf (Bahrain)', labelAr: 'العربية — خليجية (البحرين)', bcp47: 'ar-BH', whisperLanguage: 'ar', group: 'arabic', country: 'Bahrain', accuracyNote: 'Well handled.' },
  { id: 'ar-OM', label: 'Arabic — Gulf (Oman)', labelAr: 'العربية — خليجية (عُمان)', bcp47: 'ar-OM', whisperLanguage: 'ar', group: 'arabic', country: 'Oman', accuracyNote: 'Well handled.' },
  // Iraqi, Yemeni, Sudanese
  { id: 'ar-IQ', label: 'Arabic — Iraqi', labelAr: 'العربية — عراقية', bcp47: 'ar-IQ', whisperLanguage: 'ar', group: 'arabic', country: 'Iraq', accuracyNote: 'Good; some local vocabulary may be mistranscribed.' },
  { id: 'ar-YE', label: 'Arabic — Yemeni', labelAr: 'العربية — يمنية', bcp47: 'ar-YE', whisperLanguage: 'ar', group: 'arabic', country: 'Yemen', accuracyNote: 'Good; some local vocabulary may be mistranscribed.' },
  { id: 'ar-SD', label: 'Arabic — Sudanese', labelAr: 'العربية — سودانية', bcp47: 'ar-SD', whisperLanguage: 'ar', group: 'arabic', country: 'Sudan', accuracyNote: 'Good; some local vocabulary may be mistranscribed.' },
  // Maghrebi (المغاربية) — hardest for Whisper; said plainly.
  { id: 'ar-MA', label: 'Arabic — Moroccan (Darija)', labelAr: 'العربية — مغربية (الدارجة)', bcp47: 'ar-MA', whisperLanguage: 'ar', group: 'arabic', country: 'Morocco', accuracyNote: 'Hardest group for Whisper: heavy French/Amazigh influence and fast elision. Expect more errors.' },
  { id: 'ar-DZ', label: 'Arabic — Algerian (Darja)', labelAr: 'العربية — جزائرية (الدارجة)', bcp47: 'ar-DZ', whisperLanguage: 'ar', group: 'arabic', country: 'Algeria', accuracyNote: 'Hardest group for Whisper: heavy French influence. Expect more errors.' },
  { id: 'ar-TN', label: 'Arabic — Tunisian (Derja)', labelAr: 'العربية — تونسية (الدارجة)', bcp47: 'ar-TN', whisperLanguage: 'ar', group: 'arabic', country: 'Tunisia', accuracyNote: 'Hardest group for Whisper: heavy French/Italian influence. Expect more errors.' },
  { id: 'ar-LY', label: 'Arabic — Libyan', labelAr: 'العربية — ليبية', bcp47: 'ar-LY', whisperLanguage: 'ar', group: 'arabic', country: 'Libya', accuracyNote: 'Harder than Levantine/Egyptian; expect some errors on local words.' },
  // English — British first-class, alongside American.
  {
    id: 'en-GB',
    label: 'English — British (UK)',
    labelAr: 'الإنجليزية — بريطانية',
    bcp47: 'en-GB',
    whisperLanguage: 'en',
    group: 'english',
    country: 'United Kingdom',
    accuracyNote: 'Well handled, including British accents and vocabulary.',
  },
  {
    id: 'en-US',
    label: 'English — American (US)',
    labelAr: 'الإنجليزية — أمريكية',
    bcp47: 'en-US',
    whisperLanguage: 'en',
    group: 'english',
    country: 'United States',
    accuracyNote: 'Well handled.',
  },
];

export function findTranscriptionLocale(id: string): TranscriptionLocale | undefined {
  return TRANSCRIPTION_LOCALES.find((l) => l.id === id);
}

/** Unknown ids fall back to auto-detect — never reject a transcript request for a bad locale id. */
export function resolveTranscriptionLocale(id?: string): TranscriptionLocale {
  return findTranscriptionLocale(id ?? '') ?? TRANSCRIPTION_LOCALES[0];
}
