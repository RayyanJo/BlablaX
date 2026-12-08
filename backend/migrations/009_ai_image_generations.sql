-- 009_ai_image_generations.sql: free AI image generation (Round 1,
-- approved item 15) — per-user daily quota counting.
--
-- One row per SUCCESSFUL generation (a failed Pollinations call
-- consumes no quota, so nothing is recorded for it). The daily quota
-- (10 images / user / UTC calendar day) is enforced in
-- ImageGenerationService by counting rows with
-- created_at >= start-of-UTC-day. The image bytes themselves live in
-- B2 as a normal media asset (`media_assets`); this table only links
-- the generation to its asset for quota counting.
-- Idempotent (IF NOT EXISTS).
CREATE TABLE IF NOT EXISTS ai_image_generations (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL,
  media_asset_id UUID NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_ai_image_generations_user_created
  ON ai_image_generations (user_id, created_at);
