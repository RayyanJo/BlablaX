/**
 * BlablaX — `npm run migrate`: applies migrations 001–012 to Postgres,
 * in order.
 *
 * - 001_init.sql: base tables (users, conversations, messages, ...).
 * - 002_search_trgm.sql: ranked Arabic message search (pg_trgm + FTS,
 *   `content_normalized` generated column, GIN indexes). Idempotent
 *   (CREATE EXTENSION / ADD COLUMN / CREATE INDEX ... IF NOT EXISTS).
 *   Until 002 is applied, PgMessageRepository.search fails loudly, so
 *   the Render build runs this script on every deploy.
 * - 003_google_auth.sql: Google sign-in — `google_id` + `provider` on
 *   users, `password_hash` nullable (Google accounts have no password).
 *   Idempotent (IF NOT EXISTS / DROP NOT NULL no-op on re-run).
 * - 004_phase1_batch_a.sql: Phase 1 batch A — `message_reactions`
 *   table + `conversations.disappearing_seconds`. Idempotent
 *   (IF NOT EXISTS).
 * - 005_push_devices.sql: production push trigger — `push_devices`
 *   table (AES-256-GCM encrypted token + SHA-256 hash per device).
 *   Idempotent (IF NOT EXISTS).
 * - 006_starred_archive.sql: starred messages + per-user conversation
 *   archive — `starred_messages` and `conversation_archives` tables.
 *   Idempotent (IF NOT EXISTS).
 * - 007_dolphin_message_type.sql: accept message type 'dolphin' —
 *   widens the CHECK on messages.type (drops the 001 constraint by
 *   definition and re-adds it with 'dolphin'). Idempotent.
 * - 008_media_batch_b.sql: Phase 1 batch B — `stories` table (24h
 *   ephemeral stories), message type 'video' (same CHECK-widening
 *   pattern as 007), and `conversations.avatar_url` (group picture).
 *   Idempotent (IF NOT EXISTS / same drop-and-re-add for the CHECK).
 * - 009_ai_image_generations.sql: free AI image generation (Round 1,
 *   item 15) — `ai_image_generations` table for the 10/day/user quota
 *   count. Idempotent (IF NOT EXISTS).
 * - 010_session_client_info.sql: reliability round, item 11 (session
 *   limit) — `user_agent` + `ip_address` on `sessions`, for the
 *   GET /auth/sessions client descriptor. Idempotent (IF NOT EXISTS).
 * - 011_memory.sql: conversation memory (plan item 62) — `memory_imports`
 *   + `memory_import_messages` (WhatsApp import, owner-private, FTS via
 *   migration 002's normaliser), `conversation_memory_opt_in` (per-
 *   conversation AI consent, default OFF), `memory_decisions` (decisions
 *   + appointments board), `memory_guest_links` (SHA-256 token hash
 *   only), `memory_ai_usage` (daily ask+extract cap, successes only).
 *   Idempotent (IF NOT EXISTS).
 * - 012_fix_round_2.sql: fix round 2 — `muted` + `last_read_at` on
 *   conversation_participants (mute toggle, unread counts),
 *   `citations` JSONB on messages (@AI citations persistence).
 *   Idempotent (IF NOT EXISTS).
 *
 * Usage:  DATABASE_URL=postgres://blablax:<password>@localhost:5432/blablax npm run migrate
 * (or `docker compose up` — the compose stack applies 001 on first start.)
 *
 * Fails clearly (exit 1, no partial claims) when DATABASE_URL is unset or
 * Postgres is unreachable. The SQL files are idempotent for fresh databases
 * (CREATE ... IF NOT EXISTS); this is NOT a versioned migration for
 * already-provisioned databases — see the header of 001_init.sql.
 */
import { readFileSync } from 'fs';
import { join } from 'path';
import { Pool } from 'pg';

const MIGRATIONS = ['001_init.sql', '002_search_trgm.sql', '003_google_auth.sql', '004_phase1_batch_a.sql', '005_push_devices.sql', '006_starred_archive.sql', '007_dolphin_message_type.sql', '008_media_batch_b.sql', '009_ai_image_generations.sql', '010_session_client_info.sql', '011_memory.sql', '012_fix_round_2.sql'];

async function main(): Promise<void> {
  const url = process.env.DATABASE_URL;
  if (!url) {
    console.error('ERROR: DATABASE_URL is not set. Nothing was applied.');
    console.error('Set DATABASE_URL to a Postgres connection string, e.g.:');
    console.error('  DATABASE_URL=postgres://blablax:<password>@localhost:5432/blablax npm run migrate');
    process.exit(1);
  }
  const pool = new Pool({ connectionString: url, connectionTimeoutMillis: 5000 });
  try {
    for (const file of MIGRATIONS) {
      const sql = readFileSync(join(__dirname, '..', 'migrations', file), 'utf8');
      await pool.query(sql);
      console.log(`Migration ${file} applied successfully.`);
    }
    const { rows } = await pool.query(
      "SELECT table_name FROM information_schema.tables WHERE table_schema = 'public' AND table_type = 'BASE TABLE' ORDER BY table_name",
    );
    console.log(`Tables in public schema: ${rows.map((r: { table_name: string }) => r.table_name).join(', ')}`);
  } catch (err) {
    console.error(`ERROR: migration failed: ${(err as Error).message}`);
    process.exitCode = 1;
  } finally {
    await pool.end();
  }
}

main();
