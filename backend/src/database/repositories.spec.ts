/**
 * BlablaX — Persistence unit tests (Phase 3–4). No live DB or Redis needed.
 *
 * Covers:
 *  1. Repository selection: DATABASE_URL unset -> in-memory repositories and
 *     a null Redis client; DATABASE_URL/REDIS_URL set -> Pg repositories and
 *     a (lazy, never-connected) Redis client. Setting the env vars only
 *     changes which class is constructed — no connection is ever opened.
 *  2. In-memory repository round-trips (the fallback path services use).
 *  3. In-memory presence + offline queue behaviour.
 *  4. Honesty: a Pg repository pointed at an unreachable DB REJECTS with a
 *     real driver error instead of returning fabricated data.
 */
import { Test } from '@nestjs/testing';
import { ConfigModule } from '@nestjs/config';
import { Pool } from 'pg';
import { randomUUID } from 'crypto';
import configuration from '../config/configuration';
import { DatabaseModule, PG_POOL, REDIS_CLIENT } from './database.module';
import { USER_REPOSITORY, CONVERSATION_REPOSITORY, MESSAGE_REPOSITORY, SESSION_REPOSITORY, MEDIA_REPOSITORY, PRESENCE_STORE, OFFLINE_QUEUE_STORE } from './repositories';
import { InMemoryUserRepository, InMemoryConversationRepository, InMemoryMessageRepository, InMemorySessionRepository, InMemoryMediaRepository } from './in-memory-repositories';
import { PgUserRepository, PgConversationRepository, PgMessageRepository, PgSessionRepository, PgMediaRepository, PgUsageStore } from './pg-repositories';
import { InMemoryPresenceStore } from './presence-store';
import { InMemoryOfflineQueueStore } from './offline-queue-store';
import { ConversationType } from '../conversations/dto';
import { MessageType } from '../messages/dto';
import type { Message } from '../messages/messages.service';

describe('Repository selection (DatabaseModule)', () => {
  const savedDb = process.env.DATABASE_URL;
  const savedRedis = process.env.REDIS_URL;
  afterEach(() => {
    if (savedDb === undefined) delete process.env.DATABASE_URL; else process.env.DATABASE_URL = savedDb;
    if (savedRedis === undefined) delete process.env.REDIS_URL; else process.env.REDIS_URL = savedRedis;
  });

  it('uses in-memory repositories and no Redis client when no env is set', async () => {
    delete process.env.DATABASE_URL; delete process.env.REDIS_URL;
    const m = await Test.createTestingModule({ imports: [ConfigModule.forRoot({ isGlobal: true, load: [configuration] }), DatabaseModule] }).compile();
    expect(m.get(USER_REPOSITORY)).toBeInstanceOf(InMemoryUserRepository);
    expect(m.get(CONVERSATION_REPOSITORY)).toBeInstanceOf(InMemoryConversationRepository);
    expect(m.get(MESSAGE_REPOSITORY)).toBeInstanceOf(InMemoryMessageRepository);
    expect(m.get(SESSION_REPOSITORY)).toBeInstanceOf(InMemorySessionRepository);
    expect(m.get(MEDIA_REPOSITORY)).toBeInstanceOf(InMemoryMediaRepository);
    expect(m.get(PRESENCE_STORE)).toBeInstanceOf(InMemoryPresenceStore);
    expect(m.get(OFFLINE_QUEUE_STORE)).toBeInstanceOf(InMemoryOfflineQueueStore);
    expect(m.get(REDIS_CLIENT)).toBeNull();
    expect(m.get(PG_POOL)).toBeInstanceOf(Pool);
    await m.close();
  });

  it('uses Pg repositories and a lazy Redis client when env is set (no connection opened)', async () => {
    // Unreachable addresses on purpose: constructing the repositories and
    // the lazy Redis client must NOT connect, so this stays fast and green.
    process.env.DATABASE_URL = 'postgres://127.0.0.1:1/blablax';
    process.env.REDIS_URL = 'redis://127.0.0.1:6390';
    const m = await Test.createTestingModule({ imports: [ConfigModule.forRoot({ isGlobal: true, load: [configuration] }), DatabaseModule] }).compile();
    expect(m.get(USER_REPOSITORY)).toBeInstanceOf(PgUserRepository);
    expect(m.get(CONVERSATION_REPOSITORY)).toBeInstanceOf(PgConversationRepository);
    expect(m.get(MESSAGE_REPOSITORY)).toBeInstanceOf(PgMessageRepository);
    expect(m.get(SESSION_REPOSITORY)).toBeInstanceOf(PgSessionRepository);
    expect(m.get(MEDIA_REPOSITORY)).toBeInstanceOf(PgMediaRepository);
    const redis = m.get(REDIS_CLIENT);
    expect(redis).not.toBeNull();
    expect(redis.status).toBe('wait'); // lazyConnect: never connected
    await m.close();
  });
});

describe('In-memory repositories (fallback path)', () => {
  it('users: create/find/update/block/report', async () => {
    const repo = new InMemoryUserRepository();
    const a = await repo.create({ email: 'a@x.test', displayName: 'A', passwordHash: 'h' });
    const b = await repo.create({ email: 'b@x.test', displayName: 'B', passwordHash: 'h' });
    expect((await repo.findByEmail('a@x.test'))?.id).toBe(a.id);
    expect(await repo.findById('missing')).toBeUndefined();
    expect((await repo.updateProfile(a.id, { bio: 'hi' }))?.bio).toBe('hi');
    expect(await repo.updateProfile('missing', { bio: 'x' })).toBeUndefined();
    await repo.block(a.id, b.id, 'spam');
    expect(await repo.isBlocked(b.id, a.id)).toBe(true); // either direction
    expect(await repo.isBlocked(a.id, 'nobody')).toBe(false);
    expect((await repo.report(a.id, b.id, 'spam')).status).toBe('open');
    expect(await repo.listReports()).toHaveLength(1);
    expect((await repo.setBanned(b.id, true))?.banned).toBe(true);
  });

  it('conversations: create/get/list/addParticipant', async () => {
    const repo = new InMemoryConversationRepository();
    const c = await repo.create({ createdBy: 'u1', type: ConversationType.GROUP, title: 'Team', participants: [{ userId: 'u1', role: 'owner', joinedAt: new Date() }, { userId: 'u2', role: 'member', joinedAt: new Date() }] });
    expect((await repo.get(c.id))?.participants).toHaveLength(2);
    expect(await repo.listForUser('u2')).toHaveLength(1);
    expect(await repo.listForUser('u9')).toHaveLength(0);
    expect(await repo.isParticipant(c.id, 'u2')).toBe(true);
    await repo.addParticipant(c.id, 'u3', 'member');
    expect((await repo.get(c.id))?.participants).toHaveLength(3);
    expect(await repo.addParticipant('missing', 'u3', 'member')).toBeUndefined();
  });

  it('messages: create/list/edit/delete/read', async () => {
    const repo = new InMemoryMessageRepository();
    const m = await repo.create({ conversationId: 'c1', senderId: 'u1', type: MessageType.TEXT, content: 'hi' });
    expect(m.readBy).toEqual(['u1']);
    expect(await repo.list('c1', 50)).toHaveLength(1);
    expect((await repo.updateContent(m.id, 'hi!'))?.content).toBe('hi!');
    expect((await repo.addReader(m.id, 'u2'))?.readBy).toEqual(['u1', 'u2']);
    expect((await repo.addReader(m.id, 'u2'))?.readBy).toEqual(['u1', 'u2']); // no duplicates
    await repo.softDelete(m.id);
    expect(await repo.list('c1', 50)).toHaveLength(0);
  });

  it('messages: history paging returns the latest page first and walks back with before (fix #5)', async () => {
    const repo = new InMemoryMessageRepository();
    const created: Message[] = [];
    for (let i = 1; i <= 7; i++) created.push(await repo.create({ conversationId: 'c1', senderId: 'u1', type: MessageType.TEXT, content: `m${i}` }));
    // Pin distinct createdAt values so the order is insertion order, not
    // a (createdAt, id) tiebreak artefact of same-millisecond creates.
    const base = Date.now() - 7000;
    created.forEach((m, i) => { m.createdAt = new Date(base + i * 1000); });
    const all = await repo.list('c1', 100);
    expect(all.map((m) => m.content)).toEqual(['m1', 'm2', 'm3', 'm4', 'm5', 'm6', 'm7']);
    // Initial page: the newest 5, chronological within the page.
    const page1 = await repo.list('c1', 5);
    expect(page1.map((m) => m.content)).toEqual(['m3', 'm4', 'm5', 'm6', 'm7']);
    // Before the oldest id of page 1: the remaining 2, no gaps or dups.
    const page2 = await repo.list('c1', 5, { id: page1[0].id, createdAt: page1[0].createdAt });
    expect(page2.map((m) => m.content)).toEqual(['m1', 'm2']);
    expect([...page2, ...page1].map((m) => m.id)).toEqual(all.map((m) => m.id));
    expect(await repo.list('c1', 5, { id: page2[0].id, createdAt: page2[0].createdAt })).toEqual([]);
  });

  it('sessions: create/find/list/delete', async () => {
    const repo = new InMemorySessionRepository();
    const s = { id: randomUUID(), userId: 'u1', device: 'phone', createdAt: new Date(), lastSeenAt: new Date(), refreshTokenHash: 'hash' };
    await repo.create(s);
    expect((await repo.findById(s.id))?.userId).toBe('u1');
    expect(await repo.listByUser('u1')).toHaveLength(1);
    expect(await repo.deleteById(s.id)).toBe(true);
    expect(await repo.deleteById(s.id)).toBe(false);
  });

  it('media: create/find/list/attach/soft-delete', async () => {
    const repo = new InMemoryMediaRepository();
    const a = await repo.create({ s3Key: 'u1/2026-12-01/f.png', ownerId: 'u1', mimeType: 'image/png', fileName: 'f.png', fileSizeBytes: 1234, mediaType: 'image' });
    expect(a.status).toBe('uploading');
    expect((await repo.findByS3Key(a.s3Key))?.id).toBe(a.id);
    expect((await repo.markReady(a.id))?.status).toBe('ready');
    expect(await repo.listByOwner('u1')).toHaveLength(1);
    const att = await repo.attachToMessage('m1', a.id, 0);
    expect((await repo.listAttachments('m1'))[0].id).toBe(att.id);
    await repo.softDelete(a.id);
    expect(await repo.listByOwner('u1')).toHaveLength(0); // soft-deleted
  });
});

describe('In-memory presence + offline queue (fallback path)', () => {
  it('presence tracks sockets per user', async () => {
    const p = new InMemoryPresenceStore();
    await p.markOnline('u1', 's1'); await p.markOnline('u1', 's2');
    expect(await p.isOnline('u1')).toBe(true);
    expect(await p.listOnline()).toEqual(['u1']);
    await p.markOffline('u1', 's1');
    expect(await p.isOnline('u1')).toBe(true); // one socket left
    await p.markOffline('u1', 's2');
    expect(await p.isOnline('u1')).toBe(false);
  });

  it('lastSeenAt is null while online or never seen, set on last disconnect', async () => {
    const p = new InMemoryPresenceStore();
    expect(await p.lastSeenAt('u1')).toBeNull(); // never seen
    await p.markOnline('u1', 's1');
    expect(await p.lastSeenAt('u1')).toBeNull(); // online
    await p.markOffline('u1', 's1');
    const seen = await p.lastSeenAt('u1');
    expect(seen).toBeInstanceOf(Date);
    expect(seen!.getTime()).toBeLessThanOrEqual(Date.now());
    await p.markOnline('u1', 's2');
    expect(await p.lastSeenAt('u1')).toBeNull(); // reconnect clears it
  });

  it('offline queue is FIFO and drains once', async () => {
    const q = new InMemoryOfflineQueueStore();
    const m1 = { id: 'm1', conversationId: 'c1', senderId: 'u1', type: MessageType.TEXT, content: 'one', createdAt: new Date(), readBy: ['u1'] };
    const m2 = { id: 'm2', conversationId: 'c1', senderId: 'u1', type: MessageType.TEXT, content: 'two', createdAt: new Date(), readBy: ['u1'] };
    await q.enqueue('u2', m1); await q.enqueue('u2', m2);
    expect(await q.size('u2')).toBe(2);
    const drained = await q.drain('u2');
    expect(drained.map((m) => m.id)).toEqual(['m1', 'm2']); // oldest first
    expect(await q.size('u2')).toBe(0);
    expect(await q.drain('u2')).toEqual([]);
  });
});

describe('Pg repositories without a database', () => {
  it('reject with a real driver error instead of faking data', async () => {
    const pool = new Pool({ connectionString: 'postgres://127.0.0.1:1/blablax', connectionTimeoutMillis: 1000 });
    try {
      await expect(new PgUserRepository(pool).list()).rejects.toThrow();
      await expect(new PgMessageRepository(pool).list('c1', 10)).rejects.toThrow();
      await expect(new PgUsageStore(pool).sumAll(new Date(0), new Date())).rejects.toThrow();
    } finally {
      await pool.end();
    }
  });

  it('construct without opening a connection', () => {
    const pool = new Pool({ connectionString: 'postgres://127.0.0.1:1/blablax' });
    expect(new PgUserRepository(pool)).toBeInstanceOf(PgUserRepository);
    expect(new PgConversationRepository(pool)).toBeInstanceOf(PgConversationRepository);
    expect(new PgSessionRepository(pool)).toBeInstanceOf(PgSessionRepository);
    expect(new PgMediaRepository(pool)).toBeInstanceOf(PgMediaRepository);
    expect(new PgUsageStore(pool)).toBeInstanceOf(PgUsageStore);
    return pool.end();
  });
});
