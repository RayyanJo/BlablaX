-- BlablaX 007_dolphin_message_type — accept message type 'dolphin'
-- (2026-12-03).
--
-- The dolphin is the app's signature quick-reaction: a client-rendered
-- animation built from the bundled logo asset. It carries no text and no
-- media — content is empty/null, media_id is null, no upload is involved
-- — so the only server change is widening the CHECK on messages.type.
-- Everything else (persist, list, reactions, star, quote-reply, silent
-- delete, disappearing-message expiry, live `message:new`) is
-- type-agnostic and works unchanged; search never matches a dolphin
-- because it has no content (content_normalized is '' for it).
--
-- Idempotent: safe to re-run on every Render deploy (migrate.ts applies
-- 001–007 in order). The original constraint from 001_init.sql has a
-- Postgres-generated name (`messages_type_check`, the auto-name for a
-- column CHECK), so it is found by definition and dropped before the
-- named replacement is added; re-running drops the replacement by the
-- same rule and re-adds it. Note the match is on `type = ANY (...)`:
-- Postgres normalises `type IN (...)` to `= ANY (ARRAY[...])` in
-- pg_get_constraintdef, so matching the literal `IN` would find nothing
-- (and the re-add would then fail on the duplicate constraint name).
-- The `type IN` alternative is kept only as a belt-and-braces match.
DO $$
DECLARE
  c record;
BEGIN
  FOR c IN
    SELECT conname FROM pg_constraint
    WHERE conrelid = 'messages'::regclass
      AND contype = 'c'
      AND (pg_get_constraintdef(oid) LIKE '%type = ANY%'
        OR pg_get_constraintdef(oid) LIKE '%type IN%')
  LOOP
    EXECUTE 'ALTER TABLE messages DROP CONSTRAINT ' || quote_ident(c.conname);
  END LOOP;
END $$;

ALTER TABLE messages
  ADD CONSTRAINT messages_type_check
  CHECK (type IN ('text', 'image', 'video', 'file', 'voice', 'system', 'dolphin'));
