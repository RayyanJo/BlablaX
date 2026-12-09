-- 010_session_client_info.sql — reliability round, item 11 (session limit).
--
-- GET /auth/sessions returns the client descriptor per session
-- (userAgent + ip, captured at login), so the sessions table needs the
-- columns. Idempotent (IF NOT EXISTS), same convention as the other
-- additive migrations.
ALTER TABLE IF EXISTS sessions ADD COLUMN IF NOT EXISTS user_agent TEXT;
ALTER TABLE IF EXISTS sessions ADD COLUMN IF NOT EXISTS ip_address TEXT;
