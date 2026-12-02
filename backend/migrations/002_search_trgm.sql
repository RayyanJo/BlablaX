-- Migration 002 — ranked Arabic message search (pg_trgm + FTS).
--
-- NOT APPLIED to any live database. No Postgres is running in this
-- sandbox, and `npm run migrate` does not apply this file yet — apply it
-- with `psql $DATABASE_URL -f migrations/002_search_trgm.sql` on a real
-- Postgres (13+) and only then will PgMessageRepository.search use the
-- ranked query. Until then the in-memory repository ranks with the same
-- trigram coefficient (see messages/arabic-normalize.ts).
--
-- What it does:
--   1. Enables pg_trgm for trigram similarity (fuzzy / typo-tolerant
--      matching, the Postgres equivalent of the in-memory Dice score).
--   2. Adds `messages.content_normalized`, a generated column holding the
--      Arabic-normalised content (same rules as normalizeArabicText in
--      TypeScript: hamza أإآٱ→ا, ؤ→و, ئ→ي, ى→ي, ة→ه, diacritics and
--      tatweel stripped, Latin lower-cased). The generated column is
--      computed by the IMMUTABLE SQL function below, so Postgres can
--      index it; the raw `content` column is never rewritten.
--   3. GIN trigram index for similarity() and a GIN full-text index for
--      ts_rank / plainto_tsquery('simple', ...). Arabic has no Postgres
--      text-search dictionary, so 'simple' (no stemming, no stop-words)
--      is the correct configuration.

CREATE EXTENSION IF NOT EXISTS pg_trgm;

-- Immutable normalisation, mirroring backend/src/messages/arabic-normalize.ts.
-- translate() handles the one-to-one letter mappings; regexp_replace
-- strips the diacritic range U+064B–U+0652, superscript alef U+0670 and
-- tatweel U+0640.
CREATE OR REPLACE FUNCTION blablax_normalize_arabic(input text)
RETURNS text
LANGUAGE sql
IMMUTABLE
AS $$
  SELECT btrim(regexp_replace(
    lower(translate(
      input,
      'أإآٱؤئىة',
      'ااااوويه'
    )),
    '[ً-ٰٓـ]', '', 'g'
  ))
$$;

ALTER TABLE messages
  ADD COLUMN IF NOT EXISTS content_normalized text
  GENERATED ALWAYS AS (blablax_normalize_arabic(COALESCE(content, ''))) STORED;

-- Backfill is automatic for a generated column; existing rows get their
-- normalised value on ALTER TABLE.
CREATE INDEX IF NOT EXISTS messages_content_normalized_trgm_idx
  ON messages USING gin (content_normalized gin_trgm_ops);

CREATE INDEX IF NOT EXISTS messages_content_normalized_fts_idx
  ON messages USING gin (to_tsvector('simple', content_normalized));
