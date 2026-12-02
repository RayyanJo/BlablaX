/**
 * BlablaX — `npm run migrate`: applies migrations/001_init.sql to Postgres.
 *
 * Usage:  DATABASE_URL=postgres://blablax:<password>@localhost:5432/blablax npm run migrate
 * (or `docker compose up` — the compose stack applies 001 on first start.)
 *
 * Fails clearly (exit 1, no partial claims) when DATABASE_URL is unset or
 * Postgres is unreachable. The SQL file is idempotent for fresh databases
 * (CREATE ... IF NOT EXISTS); it is NOT a versioned migration for
 * already-provisioned databases — see the header of 001_init.sql.
 */
import { readFileSync } from 'fs';
import { join } from 'path';
import { Pool } from 'pg';

async function main(): Promise<void> {
  const url = process.env.DATABASE_URL;
  if (!url) {
    console.error('ERROR: DATABASE_URL is not set. Nothing was applied.');
    console.error('Set DATABASE_URL to a Postgres connection string, e.g.:');
    console.error('  DATABASE_URL=postgres://blablax:<password>@localhost:5432/blablax npm run migrate');
    process.exit(1);
  }
  const sqlPath = join(__dirname, '..', 'migrations', '001_init.sql');
  const sql = readFileSync(sqlPath, 'utf8');
  const pool = new Pool({ connectionString: url, connectionTimeoutMillis: 5000 });
  try {
    await pool.query(sql);
    const { rows } = await pool.query(
      "SELECT table_name FROM information_schema.tables WHERE table_schema = 'public' AND table_type = 'BASE TABLE' ORDER BY table_name",
    );
    console.log(`Migration 001_init.sql applied successfully. Tables in public schema: ${rows.map((r: { table_name: string }) => r.table_name).join(', ')}`);
  } catch (err) {
    console.error(`ERROR: migration failed: ${(err as Error).message}`);
    process.exitCode = 1;
  } finally {
    await pool.end();
  }
}

main();
