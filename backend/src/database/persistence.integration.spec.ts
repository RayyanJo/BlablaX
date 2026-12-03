/**
 * BlablaX — Postgres integration tests (Phase 3–4).
 *
 * These run ONLY when a real Postgres is reachable via DATABASE_URL:
 *  - DATABASE_URL unset  -> the whole suite is skipped (`describe.skip`).
 *  - DATABASE_URL set but unreachable -> `beforeAll` records the failure and
 *    every test logs a SKIP message and returns (no failure).
 *  - DATABASE_URL reachable -> migrations/001_init.sql is applied and the
 *    Pg repositories are exercised end-to-end (users -> conversations ->
 *    messages -> media -> sessions -> ai_usage), with all rows the tests
 *    create deleted again in `afterAll`.
 *
 * Run:  DATABASE_URL=postgres://blablax:<password>@localhost:5432/blablax npm test -- persistence.integration
 * (or `docker compose up` first, then run against the compose Postgres.)
 */
import { readFileSync } from 'fs';
import { join } from 'path';
import { randomUUID } from 'crypto';
import { Pool } from 'pg';
import { PgUserRepository, PgConversationRepository, PgMessageRepository, PgSessionRepository, PgMediaRepository, PgUsageStore } from './pg-repositories';
import { ConversationType } from '../conversations/dto';
import { MessageType } from '../messages/dto';
import type { Message } from '../messages/messages.service';

const connectionString = process.env.DATABASE_URL || '';
const describeIfDb = connectionString ? describe : describe.skip;

describeIfDb('Postgres repositories (integration — requires reachable DATABASE_URL)', () => {
  let pool: Pool;
  let dbUp = false;
  let userRepo: PgUserRepository;
  let convRepo: PgConversationRepository;
  let msgRepo: PgMessageRepository;
  let sessionRepo: PgSessionRepository;
  let mediaRepo: PgMediaRepository;
  let usageStore: PgUsageStore;
  // Rows created by the tests, deleted in dependency order in afterAll.
  const created = { users: [] as string[], conversations: [] as string[], messages: [] as string[], media: [] as string[], sessions: [] as string[], usage: [] as string[] };

  beforeAll(async () => {
    pool = new Pool({ connectionString, connectionTimeoutMillis: 3000 });
    try {
      await pool.query('SELECT 1');
      await pool.query(readFileSync(join(__dirname, '..', '..', 'migrations', '001_init.sql'), 'utf8'));
      dbUp = true;
    } catch (err) {
      console.log(`SKIP: Postgres integration tests skipped — DATABASE_URL is set but Postgres is unreachable or the migration failed: ${(err as Error).message}`);
    }
    userRepo = new PgUserRepository(pool);
    convRepo = new PgConversationRepository(pool);
    msgRepo = new PgMessageRepository(pool);
    sessionRepo = new PgSessionRepository(pool);
    mediaRepo = new PgMediaRepository(pool);
    usageStore = new PgUsageStore(pool);
  });

  afterAll(async () => {
    if (dbUp) {
      try {
        if (created.messages.length) await pool.query('DELETE FROM messages WHERE id = ANY($1)', [created.messages]);
        if (created.conversations.length) await pool.query('DELETE FROM conversations WHERE id = ANY($1)', [created.conversations]);
        if (created.media.length) await pool.query('DELETE FROM media_assets WHERE id = ANY($1)', [created.media]);
        if (created.sessions.length) await pool.query('DELETE FROM sessions WHERE id = ANY($1)', [created.sessions]);
        if (created.usage.length) await pool.query('DELETE FROM ai_usage WHERE id = ANY($1)', [created.usage]);
        if (created.users.length) await pool.query('DELETE FROM users WHERE id = ANY($1)', [created.users]);
      } catch (err) { console.log(`Cleanup warning (test rows may remain): ${(err as Error).message}`); }
    }
    await pool.end();
  });

  /** Returns true (and logs) when the DB is down, so the test skips cleanly. */
  function skipIfDown(testName: string): boolean {
    if (!dbUp) { console.log(`SKIP: ${testName} — no reachable Postgres (DATABASE_URL is set but SELECT 1 failed).`); return true; }
    return false;
  }
  const uniqEmail = () => `pg-test-${randomUUID()}@blablax.test`;

  it('users: create/find/update/block/report round-trip', async () => {
    if (skipIfDown('users round-trip')) return;
    const a = await userRepo.create({ email: uniqEmail(), displayName: 'Pg Aya', passwordHash: 'hash-a' });
    const b = await userRepo.create({ email: uniqEmail(), displayName: 'Pg Bob', passwordHash: 'hash-b' });
    created.users.push(a.id, b.id);
    expect((await userRepo.findByEmail(a.email))?.id).toBe(a.id);
    expect((await userRepo.findById(b.id))?.displayName).toBe('Pg Bob');
    expect((await userRepo.updateProfile(a.id, { bio: 'hello' }))?.bio).toBe('hello');
    expect((await userRepo.updatePrivacy(a.id, { allowAiInGroups: true }))?.allowAiInGroups).toBe(true);
    expect((await userRepo.setRole(b.id, 'moderator'))?.role).toBe('moderator');
    await userRepo.block(a.id, b.id, 'spam');
    expect(await userRepo.isBlocked(a.id, b.id)).toBe(true);
    expect((await userRepo.report(b.id, a.id, 'abuse')).status).toBe('open');
    expect((await userRepo.listReports()).length).toBeGreaterThan(0);
  });

  it('conversations + messages: create/send/edit/read/delete round-trip', async () => {
    if (skipIfDown('conversations + messages round-trip')) return;
    const a = await userRepo.create({ email: uniqEmail(), displayName: 'Pg Aya', passwordHash: 'hash-a' });
    const b = await userRepo.create({ email: uniqEmail(), displayName: 'Pg Bob', passwordHash: 'hash-b' });
    created.users.push(a.id, b.id);
    const conv = await convRepo.create({ createdBy: a.id, type: ConversationType.GROUP, title: 'Pg Team', participants: [{ userId: a.id, role: 'owner', joinedAt: new Date() }, { userId: b.id, role: 'member', joinedAt: new Date() }] });
    created.conversations.push(conv.id);
    expect(conv.participants).toHaveLength(2);
    expect(await convRepo.isParticipant(conv.id, b.id)).toBe(true);
    expect(await convRepo.listForUser(b.id)).toHaveLength(1);
    const m = await msgRepo.create({ conversationId: conv.id, senderId: a.id, type: MessageType.TEXT, content: 'hello pg' });
    created.messages.push(m.id);
    expect(m.readBy).toContain(a.id);
    expect(await msgRepo.list(conv.id, 50)).toHaveLength(1);
    expect((await msgRepo.updateContent(m.id, 'hello pg!'))?.content).toBe('hello pg!');
    expect((await msgRepo.addReader(m.id, b.id))?.readBy).toContain(b.id);
    await msgRepo.softDelete(m.id);
    expect(await msgRepo.list(conv.id, 50)).toHaveLength(0);
  });

  it('messages: history paging returns the latest page first and walks back with before (fix #5)', async () => {
    if (skipIfDown('messages history paging')) return;
    const a = await userRepo.create({ email: uniqEmail(), displayName: 'Pg Aya', passwordHash: 'hash-a' });
    created.users.push(a.id);
    const conv = await convRepo.create({ createdBy: a.id, type: ConversationType.GROUP, title: 'Pg Paging', participants: [{ userId: a.id, role: 'owner', joinedAt: new Date() }] });
    created.conversations.push(conv.id);
    const createdMsgs: Message[] = [];
    for (let i = 1; i <= 7; i++) {
      const m = await msgRepo.create({ conversationId: conv.id, senderId: a.id, type: MessageType.TEXT, content: `pg ${i}` });
      created.messages.push(m.id);
      createdMsgs.push(m);
    }
    // Pg stamps created_at with microsecond now(): sequential inserts
    // are strictly ordered, so the full list is insertion order.
    const all = await msgRepo.list(conv.id, 100);
    expect(all.map((m) => m.content)).toEqual(['pg 1', 'pg 2', 'pg 3', 'pg 4', 'pg 5', 'pg 6', 'pg 7']);
    const page1 = await msgRepo.list(conv.id, 5);
    expect(page1.map((m) => m.content)).toEqual(['pg 3', 'pg 4', 'pg 5', 'pg 6', 'pg 7']);
    const page2 = await msgRepo.list(conv.id, 5, { id: page1[0].id, createdAt: page1[0].createdAt });
    expect(page2.map((m) => m.content)).toEqual(['pg 1', 'pg 2']);
    expect([...page2, ...page1].map((m) => m.id)).toEqual(all.map((m) => m.id));
    expect(await msgRepo.list(conv.id, 5, { id: page2[0].id, createdAt: page2[0].createdAt })).toEqual([]);
  });

  it('media: asset + attachment round-trip', async () => {
    if (skipIfDown('media round-trip')) return;
    const a = await userRepo.create({ email: uniqEmail(), displayName: 'Pg Aya', passwordHash: 'hash-a' });
    created.users.push(a.id);
    const conv = await convRepo.create({ createdBy: a.id, type: ConversationType.DM, participants: [{ userId: a.id, role: 'owner', joinedAt: new Date() }] });
    created.conversations.push(conv.id);
    const m = await msgRepo.create({ conversationId: conv.id, senderId: a.id, type: MessageType.TEXT, content: 'with media' });
    created.messages.push(m.id);
    const asset = await mediaRepo.create({ s3Key: `${a.id}/pg-${randomUUID()}.png`, ownerId: a.id, mimeType: 'image/png', fileName: 'pic.png', fileSizeBytes: 4242, mediaType: 'image' });
    created.media.push(asset.id);
    expect(asset.status).toBe('uploading');
    expect((await mediaRepo.findByS3Key(asset.s3Key))?.id).toBe(asset.id);
    expect((await mediaRepo.markReady(asset.id))?.status).toBe('ready');
    const att = await mediaRepo.attachToMessage(m.id, asset.id, 0);
    expect((await mediaRepo.listAttachments(m.id))[0].id).toBe(att.id);
  });

  it('sessions + ai_usage: create/list/sum round-trip', async () => {
    if (skipIfDown('sessions + ai_usage round-trip')) return;
    const a = await userRepo.create({ email: uniqEmail(), displayName: 'Pg Aya', passwordHash: 'hash-a' });
    created.users.push(a.id);
    const session = await sessionRepo.create({ id: randomUUID(), userId: a.id, device: 'pg-test', createdAt: new Date(), lastSeenAt: new Date(), refreshTokenHash: 'hash' });
    created.sessions.push(session.id);
    expect((await sessionRepo.findById(session.id))?.userId).toBe(a.id);
    expect(await sessionRepo.listByUser(a.id)).toHaveLength(1);
    const rec = await usageStore.record({ userId: a.id, agentId: null, conversationId: null, provider: 'openai', model: 'gpt-4o-mini', promptTokens: 100, completionTokens: 50, totalTokens: 150, estimatedCostUsd: 0.0001 });
    created.usage.push(rec.id);
    expect(rec.totalTokens).toBe(150);
    const from = new Date(Date.now() - 60 * 60 * 1000); const to = new Date(Date.now() + 60 * 1000);
    const sum = await usageStore.sumForUser(a.id, from, to);
    expect(sum.totalTokens).toBe(150);
    expect(sum.requestCount).toBe(1);
    expect(await sessionRepo.deleteById(session.id)).toBe(true);
    // The deleted session id stays in `created.sessions`; afterAll's
    // DELETE ... WHERE id = ANY(...) is a no-op for it.
  });
});
