-- BlablaX 003_google_auth — Google sign-in (2026-12-02).
-- Adds google_id + provider to users and makes password_hash nullable
-- (Google accounts have no password; they authenticate via the Google
-- ID token verified in backend/src/auth/auth.service.ts).
-- Idempotent: safe to re-run on every Render deploy (migrate.ts applies
-- 001, 002, 003 in order). DROP NOT NULL is a no-op when already
-- nullable; ADD COLUMN / CREATE INDEX use IF NOT EXISTS.
ALTER TABLE users ALTER COLUMN password_hash DROP NOT NULL;
ALTER TABLE users ADD COLUMN IF NOT EXISTS google_id VARCHAR(255) UNIQUE;
ALTER TABLE users ADD COLUMN IF NOT EXISTS provider VARCHAR(32) NOT NULL DEFAULT 'email' CHECK (provider IN ('email', 'google'));
CREATE INDEX IF NOT EXISTS idx_users_google_id ON users(google_id);
