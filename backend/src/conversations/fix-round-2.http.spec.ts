/**
 * Fix round 2 — HTTP contract for the new routes:
 *   GET /users/blocked + DELETE /users/block/:userId (item 1)
 *   PATCH /conversations/:id/mute (item 2)
 *   DELETE /conversations/:id (item 3)
 *   POST /conversations/:id/read + GET /conversations unreadCount (item 7)
 *
 * Full app boot (real JWT auth, in-memory repos). Pins route order
 * ('blocked' must not be captured as a user id) and status codes.
 */
import { closeTestApp, createTestApp, http, registerUser, TestApp } from '../test-utils';

describe('Fix round 2 HTTP', () => {
  let t: TestApp;
  beforeEach(async () => { t = await createTestApp(); });
  afterEach(async () => { await closeTestApp(t); });

  async function twoUsersInGroup() {
    const a = await registerUser(t, 'r2http-a@blablax.test');
    const b = await registerUser(t, 'r2http-b@blablax.test');
    const conv = await http(t)
      .post('/api/v1/conversations')
      .set('Authorization', `Bearer ${a.token}`)
      .send({ type: 'group', participantIds: [b.userId], title: 'Team' })
      .expect(201);
    return { a, b, convId: conv.body.id as string };
  }

  async function send(convId: string, token: string, content: string) {
    return http(t)
      .post(`/api/v1/conversations/${convId}/messages`)
      .set('Authorization', `Bearer ${token}`)
      .send({ type: 'text', content })
      .expect(201);
  }

  describe('GET /users/blocked + DELETE /users/block/:userId', () => {
    it('lists blocked users, unblocks, and is idempotent', async () => {
      const a = await registerUser(t, 'r2http-block-a@blablax.test');
      const b = await registerUser(t, 'r2http-block-b@blablax.test');
      await http(t).get('/api/v1/users/blocked').set('Authorization', `Bearer ${a.token}`).expect(200).expect((res) => {
        expect(res.body).toEqual([]);
      });
      await http(t).post('/api/v1/users/block').set('Authorization', `Bearer ${a.token}`).send({ targetUserId: b.userId, reason: 'spam' }).expect(201);
      const listed = await http(t).get('/api/v1/users/blocked').set('Authorization', `Bearer ${a.token}`).expect(200);
      expect(listed.body).toHaveLength(1);
      expect(listed.body[0].id).toBe(b.userId);
      expect(listed.body[0].displayName).toBeDefined();
      expect(listed.body[0].email).toBeUndefined();
      expect(listed.body[0].blockedAt).toBeDefined();
      const unblocked = await http(t).delete(`/api/v1/users/block/${b.userId}`).set('Authorization', `Bearer ${a.token}`).expect(200);
      expect(unblocked.body).toEqual({ unblocked: true });
      const again = await http(t).delete(`/api/v1/users/block/${b.userId}`).set('Authorization', `Bearer ${a.token}`).expect(200);
      expect(again.body).toEqual({ unblocked: false });
      await http(t).get('/api/v1/users/blocked').set('Authorization', `Bearer ${a.token}`).expect(200).expect((res) => {
        expect(res.body).toEqual([]);
      });
    });

    it('a malformed id 404s (never 500)', async () => {
      const a = await registerUser(t, 'r2http-block-c@blablax.test');
      await http(t).delete('/api/v1/users/block/not-a-uuid').set('Authorization', `Bearer ${a.token}`).expect(404);
    });
  });

  describe('PATCH /conversations/:id/mute + POST /conversations/:id/read + unreadCount', () => {
    it('mute toggle reflects in GET /conversations; read clears unreadCount', async () => {
      const { a, b, convId } = await twoUsersInGroup();
      await send(convId, a.token, 'hello');
      await send(convId, a.token, 'again');
      // b has 2 unread.
      let list = await http(t).get('/api/v1/conversations').set('Authorization', `Bearer ${b.token}`).expect(200);
      expect(list.body).toHaveLength(1);
      expect(list.body[0].unreadCount).toBe(2);
      expect(list.body[0].muted).toBe(false);
      const muted = await http(t).patch(`/api/v1/conversations/${convId}/mute`).set('Authorization', `Bearer ${b.token}`).send({ muted: true }).expect(200);
      expect(muted.body).toEqual({ conversationId: convId, muted: true });
      list = await http(t).get('/api/v1/conversations').set('Authorization', `Bearer ${b.token}`).expect(200);
      expect(list.body[0].muted).toBe(true);
      expect(list.body[0].unreadCount).toBe(2);
      // Opening the history marks it read.
      await http(t).get(`/api/v1/conversations/${convId}/messages`).set('Authorization', `Bearer ${b.token}`).expect(200);
      list = await http(t).get('/api/v1/conversations').set('Authorization', `Bearer ${b.token}`).expect(200);
      expect(list.body[0].unreadCount).toBe(0);
      // One more message, then the explicit read endpoint.
      await send(convId, a.token, 'third');
      list = await http(t).get('/api/v1/conversations').set('Authorization', `Bearer ${b.token}`).expect(200);
      expect(list.body[0].unreadCount).toBe(1);
      const read = await http(t).post(`/api/v1/conversations/${convId}/read`).set('Authorization', `Bearer ${b.token}`).expect(201);
      expect(read.body).toEqual({ conversationId: convId, unreadCount: 0 });
      list = await http(t).get('/api/v1/conversations').set('Authorization', `Bearer ${b.token}`).expect(200);
      expect(list.body[0].unreadCount).toBe(0);
    });

    it('mute/read 403 for a non-member, 404 for unknown ids', async () => {
      const { a, convId } = await twoUsersInGroup();
      const c = await registerUser(t, 'r2http-out@blablax.test');
      await http(t).patch(`/api/v1/conversations/${convId}/mute`).set('Authorization', `Bearer ${c.token}`).send({ muted: true }).expect(403);
      await http(t).post(`/api/v1/conversations/${convId}/read`).set('Authorization', `Bearer ${c.token}`).expect(403);
      await http(t).patch('/api/v1/conversations/00000000-0000-0000-0000-000000000000/mute').set('Authorization', `Bearer ${a.token}`).send({ muted: true }).expect(404);
      await http(t).post('/api/v1/conversations/00000000-0000-0000-0000-000000000000/read').set('Authorization', `Bearer ${a.token}`).expect(404);
    });
  });

  describe('DELETE /conversations/:id', () => {
    it('group: member 403, owner deletes for everyone', async () => {
      const { a, b, convId } = await twoUsersInGroup();
      await http(t).delete(`/api/v1/conversations/${convId}`).set('Authorization', `Bearer ${b.token}`).expect(403);
      const res = await http(t).delete(`/api/v1/conversations/${convId}`).set('Authorization', `Bearer ${a.token}`).expect(200);
      expect(res.body).toEqual({ deleted: true, conversationId: convId });
      await http(t).get('/api/v1/conversations').set('Authorization', `Bearer ${a.token}`).expect(200).expect((r) => expect(r.body).toEqual([]));
      await http(t).get('/api/v1/conversations').set('Authorization', `Bearer ${b.token}`).expect(200).expect((r) => expect(r.body).toEqual([]));
      await http(t).get(`/api/v1/conversations/${convId}`).set('Authorization', `Bearer ${a.token}`).expect(404);
    });

    it('DM: either participant deletes it for both', async () => {
      const a = await registerUser(t, 'r2http-dm-a@blablax.test');
      const b = await registerUser(t, 'r2http-dm-b@blablax.test');
      const dm = await http(t)
        .post('/api/v1/conversations/dm')
        .set('Authorization', `Bearer ${a.token}`)
        .send({ userId: b.userId })
        .expect(201);
      const res = await http(t).delete(`/api/v1/conversations/${dm.body.id}`).set('Authorization', `Bearer ${b.token}`).expect(200);
      expect(res.body).toEqual({ deleted: true, conversationId: dm.body.id });
      await http(t).get('/api/v1/conversations').set('Authorization', `Bearer ${a.token}`).expect(200).expect((r) => expect(r.body).toEqual([]));
    });

    it('404 for unknown / malformed ids', async () => {
      const a = await registerUser(t, 'r2http-del-a@blablax.test');
      await http(t).delete('/api/v1/conversations/00000000-0000-0000-0000-000000000000').set('Authorization', `Bearer ${a.token}`).expect(404);
      await http(t).delete('/api/v1/conversations/not-a-uuid').set('Authorization', `Bearer ${a.token}`).expect(404);
    });
  });
});
