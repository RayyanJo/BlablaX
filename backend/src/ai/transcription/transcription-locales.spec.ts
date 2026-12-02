import { TRANSCRIPTION_LOCALES, findTranscriptionLocale, resolveTranscriptionLocale } from './transcription-locales';

describe('transcription locale registry', () => {
  it('has unique ids and a base Whisper language for every entry', () => {
    const ids = TRANSCRIPTION_LOCALES.map((l) => l.id);
    expect(new Set(ids).size).toBe(ids.length);
    for (const locale of TRANSCRIPTION_LOCALES) {
      expect(locale.label.length).toBeGreaterThan(0);
      expect(locale.accuracyNote.length).toBeGreaterThan(0);
      // Whisper only takes a base ISO-639-1 language (or '' for auto).
      expect(['', 'ar', 'en']).toContain(locale.whisperLanguage);
    }
  });

  it('covers the required Arabic dialect groups and British English', () => {
    // Levantine, Egyptian, Gulf, Iraqi, Yemeni, Maghrebi, Sudanese.
    for (const id of ['ar-JO', 'ar-PS', 'ar-SY', 'ar-LB', 'ar-EG', 'ar-SA', 'ar-AE', 'ar-KW', 'ar-QA', 'ar-BH', 'ar-OM', 'ar-IQ', 'ar-YE', 'ar-MA', 'ar-DZ', 'ar-TN', 'ar-LY', 'ar-SD']) {
      const locale = findTranscriptionLocale(id);
      expect(locale).toBeDefined();
      expect(locale!.bcp47).toBe(id);
      expect(locale!.whisperLanguage).toBe('ar');
      expect(locale!.group).toBe('arabic');
    }
    // British English is first-class, alongside American.
    const gb = findTranscriptionLocale('en-GB');
    expect(gb).toBeDefined();
    expect(gb!.bcp47).toBe('en-GB');
    expect(gb!.whisperLanguage).toBe('en');
    expect(findTranscriptionLocale('en-US')).toBeDefined();
    // MSA is its own entry.
    expect(findTranscriptionLocale('ar')!.label).toMatch(/Modern Standard/);
  });

  it('falls back to auto-detect for unknown ids', () => {
    expect(resolveTranscriptionLocale('xx-YY').id).toBe('auto');
    expect(resolveTranscriptionLocale().id).toBe('auto');
  });
});
