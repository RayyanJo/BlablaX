/**
 * Regression test for the Round 1 Render deploy failure (2026-12-09):
 * `npm run migrate` re-runs ALL migrations 001–009 on every deploy, and
 * 007 re-adds the `messages.type` CHECK. 007's list was missing 'video',
 * so its re-add failed on the live DB with:
 *   check constraint "messages_type_check" ... is violated by some row
 * (video messages exist since batch B went live 2026-12-04 — the first
 * deploy since). The backend enum is the source of truth: every
 * MessageType value must be allowed by the CHECK in 007 (and 008, which
 * must carry the identical list so the two files cannot drift again).
 *
 * Pure file-parsing test — no database needed. It fails if 'video' (or
 * any other enum value) is removed from 007 again.
 */
import * as fs from 'fs';
import * as path from 'path';
import { MessageType } from './dto';

const MIGRATIONS_DIR = path.join(__dirname, '..', '..', 'migrations');

function checkTypeList(sqlFile: string): string[] {
  const sql = fs.readFileSync(path.join(MIGRATIONS_DIR, sqlFile), 'utf8');
  const m = sql.match(/CHECK\s*\(\s*type\s+IN\s*\(([^)]*)\)\)/);
  expect(m).not.toBeNull();
  const list = m![1].match(/'([^']+)'/g)!.map((q) => q.replace(/'/g, ''));
  expect(list.length).toBeGreaterThan(0);
  return list;
}

describe('messages.type CHECK in migrations', () => {
  it('007 allows every MessageType enum value (incl. video)', () => {
    const list007 = checkTypeList('007_dolphin_message_type.sql');
    for (const t of Object.values(MessageType)) {
      expect(list007).toContain(t);
    }
  });

  it('007 and 008 carry the identical type list (no drift)', () => {
    const list007 = checkTypeList('007_dolphin_message_type.sql').slice().sort();
    const list008 = checkTypeList('008_media_batch_b.sql').slice().sort();
    expect(list007).toEqual(list008);
  });
});
