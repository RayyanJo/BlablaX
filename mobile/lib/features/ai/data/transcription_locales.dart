/// Transcription locale / dialect registry — the Flutter mirror of
/// `backend/src/ai/transcription/transcription-locales.ts`.
///
/// Keep the ids in sync with the backend: `POST /ai/transcribe` takes
/// `language` = one of these ids. The `bcp47` tag is metadata shown on
/// transcripts; Whisper itself only gets the base language (`ar`/`en`),
/// so per-dialect accuracy varies — Maghrebi dialects are hardest.
/// See the backend file for the full honesty note.
class TranscriptionLocale {
  const TranscriptionLocale({
    required this.id,
    required this.label,
    required this.labelAr,
    required this.bcp47,
    required this.group,
    this.country,
    required this.accuracyNote,
  });

  final String id;
  final String label;
  final String labelAr;
  final String bcp47;
  final String group; // 'auto' | 'arabic' | 'english'
  final String? country;
  final String accuracyNote;
}

const List<TranscriptionLocale> transcriptionLocales = <TranscriptionLocale>[
  TranscriptionLocale(
    id: 'auto',
    label: 'Auto-detect',
    labelAr: 'اكتشاف تلقائي',
    bcp47: '',
    group: 'auto',
    accuracyNote: 'Whisper detects the language itself. Use when unsure.',
  ),
  TranscriptionLocale(
    id: 'ar',
    label: 'Arabic — Modern Standard (MSA)',
    labelAr: 'العربية — الفصحى',
    bcp47: 'ar',
    group: 'arabic',
    accuracyNote: 'Best accuracy of all Arabic variants.',
  ),
  // Levantine (الشامية)
  TranscriptionLocale(id: 'ar-JO', label: 'Arabic — Levantine (Jordan)', labelAr: 'العربية — شامية (الأردن)', bcp47: 'ar-JO', group: 'arabic', country: 'Jordan', accuracyNote: 'Well handled; close to MSA in structure.'),
  TranscriptionLocale(id: 'ar-PS', label: 'Arabic — Levantine (Palestine)', labelAr: 'العربية — شامية (فلسطين)', bcp47: 'ar-PS', group: 'arabic', country: 'Palestine', accuracyNote: 'Well handled; close to MSA in structure.'),
  TranscriptionLocale(id: 'ar-SY', label: 'Arabic — Levantine (Syria)', labelAr: 'العربية — شامية (سوريا)', bcp47: 'ar-SY', group: 'arabic', country: 'Syria', accuracyNote: 'Well handled; close to MSA in structure.'),
  TranscriptionLocale(id: 'ar-LB', label: 'Arabic — Levantine (Lebanon)', labelAr: 'العربية — شامية (لبنان)', bcp47: 'ar-LB', group: 'arabic', country: 'Lebanon', accuracyNote: 'Well handled; close to MSA in structure.'),
  // Egyptian (المصرية)
  TranscriptionLocale(id: 'ar-EG', label: 'Arabic — Egyptian', labelAr: 'العربية — مصرية', bcp47: 'ar-EG', group: 'arabic', country: 'Egypt', accuracyNote: 'Well handled; the most widely represented dialect in training data.'),
  // Gulf (الخليجية)
  TranscriptionLocale(id: 'ar-SA', label: 'Arabic — Gulf (Saudi Arabia)', labelAr: 'العربية — خليجية (السعودية)', bcp47: 'ar-SA', group: 'arabic', country: 'Saudi Arabia', accuracyNote: 'Well handled.'),
  TranscriptionLocale(id: 'ar-AE', label: 'Arabic — Gulf (UAE)', labelAr: 'العربية — خليجية (الإمارات)', bcp47: 'ar-AE', group: 'arabic', country: 'United Arab Emirates', accuracyNote: 'Well handled.'),
  TranscriptionLocale(id: 'ar-KW', label: 'Arabic — Gulf (Kuwait)', labelAr: 'العربية — خليجية (الكويت)', bcp47: 'ar-KW', group: 'arabic', country: 'Kuwait', accuracyNote: 'Well handled.'),
  TranscriptionLocale(id: 'ar-QA', label: 'Arabic — Gulf (Qatar)', labelAr: 'العربية — خليجية (قطر)', bcp47: 'ar-QA', group: 'arabic', country: 'Qatar', accuracyNote: 'Well handled.'),
  TranscriptionLocale(id: 'ar-BH', label: 'Arabic — Gulf (Bahrain)', labelAr: 'العربية — خليجية (البحرين)', bcp47: 'ar-BH', group: 'arabic', country: 'Bahrain', accuracyNote: 'Well handled.'),
  TranscriptionLocale(id: 'ar-OM', label: 'Arabic — Gulf (Oman)', labelAr: 'العربية — خليجية (عُمان)', bcp47: 'ar-OM', group: 'arabic', country: 'Oman', accuracyNote: 'Well handled.'),
  // Iraqi, Yemeni, Sudanese
  TranscriptionLocale(id: 'ar-IQ', label: 'Arabic — Iraqi', labelAr: 'العربية — عراقية', bcp47: 'ar-IQ', group: 'arabic', country: 'Iraq', accuracyNote: 'Good; some local vocabulary may be mistranscribed.'),
  TranscriptionLocale(id: 'ar-YE', label: 'Arabic — Yemeni', labelAr: 'العربية — يمنية', bcp47: 'ar-YE', group: 'arabic', country: 'Yemen', accuracyNote: 'Good; some local vocabulary may be mistranscribed.'),
  TranscriptionLocale(id: 'ar-SD', label: 'Arabic — Sudanese', labelAr: 'العربية — سودانية', bcp47: 'ar-SD', group: 'arabic', country: 'Sudan', accuracyNote: 'Good; some local vocabulary may be mistranscribed.'),
  // Maghrebi (المغاربية) — hardest for Whisper; said plainly.
  TranscriptionLocale(id: 'ar-MA', label: 'Arabic — Moroccan (Darija)', labelAr: 'العربية — مغربية (الدارجة)', bcp47: 'ar-MA', group: 'arabic', country: 'Morocco', accuracyNote: 'Hardest group for Whisper: heavy French/Amazigh influence. Expect more errors.'),
  TranscriptionLocale(id: 'ar-DZ', label: 'Arabic — Algerian (Darja)', labelAr: 'العربية — جزائرية (الدارجة)', bcp47: 'ar-DZ', group: 'arabic', country: 'Algeria', accuracyNote: 'Hardest group for Whisper: heavy French influence. Expect more errors.'),
  TranscriptionLocale(id: 'ar-TN', label: 'Arabic — Tunisian (Derja)', labelAr: 'العربية — تونسية (الدارجة)', bcp47: 'ar-TN', group: 'arabic', country: 'Tunisia', accuracyNote: 'Hardest group for Whisper: heavy French/Italian influence. Expect more errors.'),
  TranscriptionLocale(id: 'ar-LY', label: 'Arabic — Libyan', labelAr: 'العربية — ليبية', bcp47: 'ar-LY', group: 'arabic', country: 'Libya', accuracyNote: 'Harder than Levantine/Egyptian; expect some errors on local words.'),
  // English — British first-class, alongside American.
  TranscriptionLocale(
    id: 'en-GB',
    label: 'English — British (UK)',
    labelAr: 'الإنجليزية — بريطانية',
    bcp47: 'en-GB',
    group: 'english',
    country: 'United Kingdom',
    accuracyNote: 'Well handled, including British accents and vocabulary.',
  ),
  TranscriptionLocale(
    id: 'en-US',
    label: 'English — American (US)',
    labelAr: 'الإنجليزية — أمريكية',
    bcp47: 'en-US',
    group: 'english',
    country: 'United States',
    accuracyNote: 'Well handled.',
  ),
];

TranscriptionLocale findTranscriptionLocale(String id) {
  return transcriptionLocales.firstWhere(
    (TranscriptionLocale l) => l.id == id,
    orElse: () => transcriptionLocales.first,
  );
}
