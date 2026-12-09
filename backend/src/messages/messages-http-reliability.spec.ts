/**
 * Reliability round — HTTP coverage for items 7, 8b and 8c.
 *
 * Fail-first: pins the HTTP contract —
 *   - GET /messages/search with an empty / whitespace-only / missing q → 400
 *   - GET /messages/search with a real query → 200
 *   - a malformed conversation id on the messages routes → 404 (never 500)
 *   - a malformed message id on edit / delete / read → 404 (never 500)
 *   - a malformed conversation id on PATCH /conversations/:id/disappearing → 404
 *   - empty text / media without mediaId over HTTP → 400 (item 7)
 */
import { closeTestApp, createTestApp, http, registerUser, TestApp } from '../test-utils';

describe('Messages HTTP — reliability items 7, 8b, 8c', () => {
  let t: TestApp;
  beforeEach(async () => { t = await createTestApp(); });
  afterEach(async () => { await closeTestApp(t); });

  async function groupWithHello() {
    const a = await registerUser(t, 'rel-a@blablax.test');
    const b = await registerUser(t, 'rel-b@blablax.test');
    const conv = await http(t)
      .post('/api/v1/conversations')
      .set('Authorization', `Bearer ${a.token}`)
      .send({ type: 'group', participantIds: [b.userId], title: 'Team' })
      .expect(201);
    const sent = await http(t)
      .post(`/api/v1/conversations/${conv.body.id}/messages`)
      .set('Authorization', `Bearer ${a.token}`)
      .send({ type: 'text', content: 'hello world' })
      .expect(201);
    return { a, b, convId: conv.body.id as string, messageId: sent.body.id as string };
  }

  describe('GET /messages/search (item 8b)', () => {
    it('empty / whitespace-only / missing q → 400', async () => {
      const { a } = await groupWithHello();
      await http(t).get('/api/v1/messages/search?q=').set('Authorization', `Bearer ${a.token}`).expect(400);
      await http(t).get('/api/v1/messages/search?q=%20%20').set('Authorization', `Bearer ${a.token}`).expect(400);
      await http(t).get('/api/v1/messages/search').set('Authorization', `Bearer ${a.token}`).expect(400);
    });

    it('a real query → 200 with results', async () => {
      const { a } = await groupWithHello();
      const res = await http(t)
        .get('/api/v1/messages/search?q=hello')
        .set('Authorization', `Bearer ${a.token}`)
        .expect(200);
      expect(res.body.count).toBeGreaterThanOrEqual(1);
      expect(res.body.results[0].content).toContain('hello');
    });
  });

  describe('malformed ids → 404, never 500 (item 8c)', () => {
    it('malformed conversation id on send / list → 404', async () => {
      const { a } = await groupWithHello();
      await http(t)
        .post('/api/v1/conversations/not-a-uuid/messages')
        .set('Authorization', `Bearer ${a.token}`)
        .send({ type: 'text', content: 'hi' })
        .expect(404);
      await http(t)
        .get('/api/v1/conversations/not-a-uuid/messages')
        .set('Authorization', `Bearer ${a.token}`)
        .expect(404);
    });

    it('malformed message id on edit / delete / read → 404', async () => {
      const { a, convId } = await groupWithHello();
      await http(t)
        .patch(`/api/v1/conversations/${convId}/messages/not-a-uuid`)
        .set('Authorization', `Bearer ${a.token}`)
        .send({ content: 'x' })
        .expect(404);
      await http(t)
        .delete(`/api/v1/conversations/${convId}/messages/not-a-uuid`)
        .set('Authorization', `Bearer ${a.token}`)
        .expect(404);
      await http(t)
        .post(`/api/v1/conversations/${convId}/messages/not-a-uuid/read`)
        .set('Authorization', `Bearer ${a.token}`)
        .expect(404);
    });

    it('malformed conversation id on PATCH /conversations/:id/disappearing → 404', async () => {
      const { a } = await groupWithHello();
      await http(t)
        .patch('/api/v1/conversations/not-a-uuid/disappearing')
        .set('Authorization', `Bearer ${a.token}`)
        .send({ seconds: 86400 })
        .expect(404);
    });
  });

  describe('input validation over HTTP (item 7)', () => {
    it('empty text → 400; image without mediaId → 400', async () => {
      const { a, convId } = await groupWithHello();
      await http(t)
        .post(`/api/v1/conversations/${convId}/messages`)
        .set('Authorization', `Bearer ${a.token}`)
        .send({ type: 'text', content: '   ' })
        .expect(400);
      await http(t)
        .post(`/api/v1/conversations/${convId}/messages`)
        .set('Authorization', `Bearer ${a.token}`)
        .send({ type: 'image' })
        .expect(400);
    });
  });
});
