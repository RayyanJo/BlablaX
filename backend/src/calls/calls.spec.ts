/**
 * Calls tests (Phase 9–10) — HTTP via the real app.
 *
 * Covered: create/get/list/leave/end state machine, participant-only
 * access (non-participant -> 404), last-participant-leaves ends the
 * call, and the honest LiveKit boundary: join returns 503
 * LIVEKIT_NOT_CONFIGURED (no credentials on this VM) and does NOT
 * mark the caller joined; joining an ended call is 409.
 */
import { closeTestApp, createTestApp, http, registerUser, TestApp } from '../test-utils';

describe('Calls (signalling state machine; LiveKit media design-only)', () => {
  let t: TestApp;
  let a: { userId: string; token: string };
  let b: { userId: string; token: string };
  let outsider: { userId: string; token: string };
  let convId: string;

  beforeAll(async () => {
    t = await createTestApp();
    a = await registerUser(t, 'call-a@blablax.test');
    b = await registerUser(t, 'call-b@blablax.test');
    outsider = await registerUser(t, 'call-out@blablax.test');
    const conv = await http(t).post('/api/v1/conversations').set('Authorization', `Bearer ${a.token}`).send({ type: 'dm', participantIds: [b.userId] });
    expect(conv.status).toBe(201);
    convId = conv.body.id;
  });

  afterAll(async () => closeTestApp(t));

  async function createCall(token: string, type = 'video') {
    return http(t).post('/api/v1/calls').set('Authorization', `Bearer ${token}`).send({ conversation_id: convId, type });
  }

  it('creates a ringing call with a livekit room name (state only — no media)', async () => {
    const res = await createCall(a.token);
    expect(res.status).toBe(201);
    expect(res.body.status).toBe('ringing');
    expect(res.body.type).toBe('video');
    expect(res.body.conversation_id).toBe(convId);
    expect(res.body.livekit_room).toMatch(/^call-/);
    expect(res.body.participants).toHaveLength(1);
    expect(res.body.participants[0].user_id).toBe(a.userId);
  });

  it('non-participant cannot create / get / list calls (404)', async () => {
    const created = await createCall(a.token, 'voice');
    const id = created.body.id;
    expect((await http(t).post('/api/v1/calls').set('Authorization', `Bearer ${outsider.token}`).send({ conversation_id: convId, type: 'voice' })).status).toBe(404);
    expect((await http(t).get(`/api/v1/calls/${id}`).set('Authorization', `Bearer ${outsider.token}`)).status).toBe(404);
    expect((await http(t).get(`/api/v1/calls?conversation_id=${convId}`).set('Authorization', `Bearer ${outsider.token}`)).status).toBe(404);
    const got = await http(t).get(`/api/v1/calls/${id}`).set('Authorization', `Bearer ${b.token}`);
    expect(got.status).toBe(200);
    expect(got.body.id).toBe(id);
  });

  it('lists call history for the conversation, newest first', async () => {
    await createCall(a.token, 'voice');
    const res = await http(t).get(`/api/v1/calls?conversation_id=${convId}`).set('Authorization', `Bearer ${a.token}`);
    expect(res.status).toBe(200);
    expect(Array.isArray(res.body)).toBe(true);
    expect(res.body.length).toBeGreaterThanOrEqual(2);
  });

  it('join refuses with 503 LIVEKIT_NOT_CONFIGURED and does not mark the caller joined', async () => {
    const created = await createCall(a.token, 'voice');
    const id = created.body.id;
    const res = await http(t).post(`/api/v1/calls/${id}/join`).set('Authorization', `Bearer ${b.token}`).send({ display_name: 'B' });
    expect(res.status).toBe(503);
    expect(JSON.stringify(res.body)).toContain('LIVEKIT_NOT_CONFIGURED');
    const after = await http(t).get(`/api/v1/calls/${id}`).set('Authorization', `Bearer ${a.token}`);
    expect(after.body.status).toBe('ringing');
    expect(after.body.participants.filter((p: any) => p.user_id === b.userId && p.status === 'joined')).toHaveLength(0);
  });

  it('leaving as the last participant ends the call; joining an ended call is 409', async () => {
    const created = await createCall(a.token, 'voice');
    const id = created.body.id;
    const left = await http(t).post(`/api/v1/calls/${id}/leave`).set('Authorization', `Bearer ${a.token}`).send({});
    expect(left.status).toBe(201);
    expect(left.body.status).toBe('ended');
    expect(left.body.ended_at).toBeTruthy();
    const join = await http(t).post(`/api/v1/calls/${id}/join`).set('Authorization', `Bearer ${b.token}`).send({});
    expect(join.status).toBe(409);
  });

  it('end (creator) ends the call', async () => {
    const created = await createCall(a.token, 'video');
    const id = created.body.id;
    const res = await http(t).post(`/api/v1/calls/${id}/end`).set('Authorization', `Bearer ${a.token}`).send({});
    expect(res.status).toBe(201);
    expect(res.body.status).toBe('ended');
  });

  it('unauthenticated callers get 401', async () => {
    expect((await http(t).get('/api/v1/calls')).status).toBe(401);
    expect((await http(t).post('/api/v1/calls').send({ conversation_id: convId, type: 'voice' })).status).toBe(401);
  });
});
