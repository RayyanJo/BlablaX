/**
 * BlablaX — `npm run migrate`: applies migrations 001 and 002 to Postgres,
 * in order.
 *
 * - 001_init.sql: base tables (users, conversations, messages, ...).
 * - 002_search_trgm.sql: ranked Arabic message search (pg_trgm + FTS,
 *   `content_normalized` generated column, GIN indexes). Idempotent
 *   (CREATE EXTENSION / ADD COLUMN / CREATE INDEX ... IF NOT EXISTS).
 *   Until 002 is applied, PgMessageRepository.search fails loudly, so
 *   the Render build runs this script on every deploy.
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

const MIGRATIONS = ['001_init.sql', '002_search_trgm.sql'];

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
