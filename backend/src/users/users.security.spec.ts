/**
 * Users security spec (Part B): user-info leak + /users/search 500.
 *
 * - GET /users/:id must return the FULL view only to the user themself;
 *   any other authenticated user gets ONLY {id, displayName, bio, avatarUrl}.
 * - GET /users/search?q= must exist (declared before :id) and return only
 *   safe public views; an empty/blank query returns [].
 * - GET /users/:id with a non-UUID id must 404, never 500 (Pg used to
 *   throw "invalid input syntax for type uuid" via findById).
 */
import { NotFoundException } from '@nestjs/common';
import { UsersService } from './users.service';
import { InMemoryUserRepository } from '../database/in-memory-repositories';
import { closeTestApp, createTestApp, http, registerUser, TestApp } from '../test-utils';

const FORBIDDEN_KEYS = ['email', 'passwordHash', 'plan', 'role', 'banned', 'googleId', 'provider', 'privacy'];

function expectSafeOnly(view: Record<string, unknown>) {
  expect(Object.keys(view).sort()).toEqual(expect.arrayContaining(['id', 'displayName']));
  for (const key of FORBIDDEN_KEYS) expect(view).not.toHaveProperty(key);
  for (const key of Object.keys(view)) expect(['id', 'displayName', 'bio', 'avatarUrl']).toContain(key);
}

describe('UsersService.getViewFor', () => {
  it('throws NotFoundException for an unknown id', async () => {
    const s = new UsersService(new InMemoryUserRepository());
    await expect(s.getViewFor('00000000-0000-0000-0000-000000000000', '00000000-0000-0000-0000-000000000000')).rejects.toThrow(NotFoundException);
  });

  it('returns the full view (own data) when viewerId === id', async () => {
    const s = new UsersService(new InMemoryUserRepository());
    const u = await s.create({ email: 'self@x.test', displayName: 'Self', passwordHash: 'h', googleId: 'g-1', provider: 'google' });
    await s.updateProfile(u.id, { bio: 'Hi', avatarUrl: 'https://cdn.example/a.png' });
    const view = await s.getViewFor(u.id, u.id);
    expect(view).toHaveProperty('email', 'self@x.test');
    expect(view).toHaveProperty('plan');
    expect(view).toHaveProperty('role', 'user');
    expect(view).toHaveProperty('privacy');
    expect(view).toHaveProperty('googleId', 'g-1');
    expect(view).toHaveProperty('provider', 'google');
    expect(view).not.toHaveProperty('passwordHash');
  });

  it('returns ONLY the safe public view for another user — never email/plan/role/banned/googleId/provider/privacy', async () => {
    const s = new UsersService(new InMemoryUserRepository());
    const a = await s.create({ email: 'a@x.test', displayName: 'A', passwordHash: 'h' });
    const b = await s.create({ email: 'b-secret@x.test', displayName: 'Bee', passwordHash: 'h', googleId: 'g-2', provider: 'google' });
    await s.setPlan(b.id, 'pro');
    await s.updateProfile(b.id, { bio: 'Bee bio', avatarUrl: 'https://cdn.example/b.png' });
    const view = await s.getViewFor(b.id, a.id);
    expect(view).toEqual({ id: b.id, displayName: 'Bee', bio: 'Bee bio', avatarUrl: 'https://cdn.example/b.png' });
    expectSafeOnly(view as Record<string, unknown>);
  });

  it('safe view omits bio/avatarUrl when the record has none', async () => {
    const s = new UsersService(new InMemoryUserRepository());
    const a = await s.create({ email: 'a@x.test', displayName: 'A', passwordHash: 'h' });
    const b = await s.create({ email: 'b@x.test', displayName: 'B', passwordHash: 'h' });
    const view = await s.getViewFor(b.id, a.id);
    expect(view).toEqual({ id: b.id, displayName: 'B' });
  });
});

describe('UsersService.getPublicProfile', () => {
  it('404s (never 500s) a non-UUID id', async () => {
    const s = new UsersService(new InMemoryUserRepository());
    await expect(s.getPublicProfile('not-a-uuid')).rejects.toThrow(NotFoundException);
    await expect(s.getPublicProfile('search')).rejects.toThrow(NotFoundException);
  });
});

describe('UsersService.searchPublic', () => {
  it('returns [] for an empty query', async () => {
    const s = new UsersService(new InMemoryUserRepository());
    await s.create({ email: 'a@x.test', displayName: 'Alice', passwordHash: 'h' });
    await expect(s.searchPublic('')).resolves.toEqual([]);
  });

  it('returns [] for a whitespace-only query (and never hits the repo with it)', async () => {
    const s = new UsersService(new InMemoryUserRepository());
    await s.create({ email: 'a@x.test', displayName: 'Alice', passwordHash: 'h' });
    await expect(s.searchPublic('   ')).resolves.toEqual([]);
  });

  it('maps every result to the safe public view — never email', async () => {
    const s = new UsersService(new InMemoryUserRepository());
    await s.create({ email: 'alice-secret@x.test', displayName: 'Alice', passwordHash: 'h' });
    await s.create({ email: 'bob@x.test', displayName: 'Alicia', passwordHash: 'h' });
    const results = await s.searchPublic('ali');
    expect(results.length).toBeGreaterThanOrEqual(1);
    for (const r of results) expectSafeOnly(r as Record<string, unknown>);
    expect(JSON.stringify(results)).not.toContain('alice-secret@x.test');
  });
});

describe('UsersController (HTTP)', () => {
  let t: TestApp;

  beforeEach(async () => { t = await createTestApp(); });
  afterEach(async () => { await closeTestApp(t); });

  it('GET /users/search?q= returns safe public views (route exists, declared before :id)', async () => {
    const me = await registerUser(t, 'seeker@blablax.test', 'Seeker');
    const other = await registerUser(t, 'found-secret@blablax.test', 'Findable One');
    void other;
    const res = await http(t).get('/api/v1/users/search?q=Findable').set('Authorization', `Bearer ${me.token}`).expect(200);
    expect(Array.isArray(res.body)).toBe(true);
    expect(res.body.length).toBeGreaterThanOrEqual(1);
    for (const r of res.body) expectSafeOnly(r);
    expect(JSON.stringify(res.body)).not.toContain('found-secret@blablax.test');
  });

  it('GET /users/search without q returns []', async () => {
    const me = await registerUser(t, 'seeker2@blablax.test', 'Seeker');
    const res = await http(t).get('/api/v1/users/search').set('Authorization', `Bearer ${me.token}`).expect(200);
    expect(res.body).toEqual([]);
  });

  it('GET /users/:id returns the safe view for another user', async () => {
    const me = await registerUser(t, 'viewer@blablax.test', 'Viewer');
    const other = await registerUser(t, 'target-secret@blablax.test', 'Target');
    const res = await http(t).get(`/api/v1/users/${other.userId}`).set('Authorization', `Bearer ${me.token}`).expect(200);
    expectSafeOnly(res.body);
    expect(res.body.displayName).toBe('Target');
  });

  it('GET /users/:id returns the full view for the caller themself', async () => {
    const me = await registerUser(t, 'selfview@blablax.test', 'SelfView');
    const res = await http(t).get(`/api/v1/users/${me.userId}`).set('Authorization', `Bearer ${me.token}`).expect(200);
    expect(res.body).toHaveProperty('email', 'selfview@blablax.test');
    expect(res.body).not.toHaveProperty('passwordHash');
  });

  it('GET /users/:id with a non-UUID id returns 404, never 500', async () => {
    const me = await registerUser(t, 'uuidcheck@blablax.test', 'UuidCheck');
    await http(t).get('/api/v1/users/not-a-uuid').set('Authorization', `Bearer ${me.token}`).expect(404);
  });

  it('GET /users/:id with a valid but unknown UUID returns 404', async () => {
    const me = await registerUser(t, 'unknowncheck@blablax.test', 'UnknownCheck');
    await http(t).get('/api/v1/users/00000000-0000-0000-0000-000000000000').set('Authorization', `Bearer ${me.token}`).expect(404);
  });
});
