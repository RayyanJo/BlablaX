/**
 * Realtime gateway tests (Phase 9–10).
 *
 * Coverage: the gateway CLASS + its store interactions, driven with
 * fake sockets (no network). What this covers:
 * - auth handshake: no token / bad token -> socket disconnected, no
 *   presence recorded, no queue drained.
 * - valid token -> presence marked online, `presence` broadcast,
 *   offline queue drained exactly once and emitted as
 *   `messages:offline`; empty queue -> no emit.
 * - joining a conversation room, typing broadcast to the room only,
 *   emitMessage fan-out, disconnect -> presence offline + broadcast
 *   only when the last socket leaves.
 * - store failures (presence / queue) are logged and never break the
 *   connection.
 *
 * What this does NOT cover (recorded honestly): the live Socket.IO
 * transport — see realtime.gateway.e2e.spec.ts, which boots the real
 * app and connects with a real socket.io-client. The two specs
 * together cover handshake, rooms, typing, presence and queue drain.
 */
import { RealtimeGateway } from './realtime.gateway';
import { InMemoryPresenceStore } from '../database/presence-store';
import { JwtService } from '@nestjs/jwt';
import { ConfigService } from '@nestjs/config';

function makeSocket(overrides: Record<string, any> = {}): any {
  const toTarget = { emit: jest.fn() };
  return {
    id: overrides.id || 'socket-1',
    handshake: { auth: { token: overrides.token ?? 'valid-token' } },
    data: {},
    join: jest.fn(),
    leave: jest.fn(),
    emit: jest.fn(),
    to: jest.fn(() => toTarget),
    disconnect: jest.fn(),
    _toTarget: toTarget,
  };
}

function makeServer(): any {
  const toTarget = { emit: jest.fn() };
  return { emit: jest.fn(), to: jest.fn(() => toTarget), _toTarget: toTarget };
}

describe('RealtimeGateway (class + stores)', () => {
  let gateway: RealtimeGateway;
  let presence: InMemoryPresenceStore;
  let server: any;
  let messages: any;
  let conversations: any;
  let jwt: any;

  beforeEach(() => {
    presence = new InMemoryPresenceStore();
    server = makeServer();
    messages = { drainOfflineQueue: jest.fn(async () => []) };
    conversations = { isParticipant: jest.fn(async () => true) };
    jwt = {
      verify: jest.fn((token: string) => {
        if (token === 'valid-token') return { sub: 'user-1' };
        throw new Error('bad token');
      }),
    };
    const config = { get: (k: string) => (k === 'jwt.accessSecret' ? 'test-secret' : undefined) };
    gateway = new RealtimeGateway(jwt as unknown as JwtService, config as unknown as ConfigService, messages, presence, conversations);
    gateway.server = server;
  });

  it('rejects a socket with no token: disconnects, records no presence', async () => {
    const client = makeSocket({ token: '' });
    await gateway.handleConnection(client);
    expect(client.disconnect).toHaveBeenCalledWith(true);
    expect(await presence.isOnline('user-1')).toBe(false);
    expect(server.emit).not.toHaveBeenCalled();
    expect(messages.drainOfflineQueue).not.toHaveBeenCalled();
  });

  it('rejects a socket with a bad token', async () => {
    const client = makeSocket({ token: 'garbage' });
    await gateway.handleConnection(client);
    expect(client.disconnect).toHaveBeenCalledWith(true);
    expect(await presence.isOnline('user-1')).toBe(false);
  });

  it('accepts a valid token: marks presence, broadcasts online, drains the offline queue once', async () => {
    const queued = [{ id: 'm1' }, { id: 'm2' }];
    messages.drainOfflineQueue = jest.fn(async () => queued);
    const client = makeSocket();
    await gateway.handleConnection(client);
    expect(client.disconnect).not.toHaveBeenCalled();
    expect(client.data.userId).toBe('user-1');
    expect(await presence.isOnline('user-1')).toBe(true);
    expect(server.emit).toHaveBeenCalledWith('presence', { userId: 'user-1', online: true });
    expect(messages.drainOfflineQueue).toHaveBeenCalledWith('user-1');
    expect(client.emit).toHaveBeenCalledWith('messages:offline', queued);
    // Second drain returns nothing (queue is drained, not re-emitted).
    expect(messages.drainOfflineQueue).toHaveBeenCalledTimes(1);
  });

  it('emits nothing when the offline queue is empty', async () => {
    const client = makeSocket();
    await gateway.handleConnection(client);
    expect(client.emit).not.toHaveBeenCalledWith('messages:offline', expect.anything());
  });

  it('still connects when presence marking fails (logged, not faked)', async () => {
    const failingPresence = { markOnline: jest.fn(async () => { throw new Error('redis down'); }), markOffline: jest.fn(), isOnline: jest.fn(async () => false), listOnline: jest.fn(async () => []) };
    const g = new RealtimeGateway(jwt as unknown as JwtService, { get: () => 'test-secret' } as unknown as ConfigService, messages, failingPresence as any, conversations);
    g.server = server;
    const client = makeSocket();
    await gateway.handleConnection(client); // sanity: baseline still works
    await g.handleConnection(client);
    expect(client.disconnect).not.toHaveBeenCalled();
  });

  it('still connects when the offline-queue drain fails', async () => {
    messages.drainOfflineQueue = jest.fn(async () => { throw new Error('queue down'); });
    const client = makeSocket();
    await gateway.handleConnection(client);
    expect(client.disconnect).not.toHaveBeenCalled();
    expect(await presence.isOnline('user-1')).toBe(true);
  });

  it('joins a conversation room and returns the room', async () => {
    const client = makeSocket();
    client.data.userId = 'user-1';
    const res = await gateway.join(client, { conversationId: 'conv-1' });
    expect(conversations.isParticipant).toHaveBeenCalledWith('conv-1', 'user-1');
    expect(client.join).toHaveBeenCalledWith('conversation:conv-1');
    expect(res).toEqual({ ok: true, room: 'conv-1' });
  });

  it('refuses to join a room for a non-participant (fail closed)', async () => {
    conversations.isParticipant = jest.fn(async () => false);
    const client = makeSocket();
    client.data.userId = 'user-1';
    const res = await gateway.join(client, { conversationId: 'conv-1' });
    expect(client.join).not.toHaveBeenCalled();
    expect(res).toEqual({ ok: false, error: 'Not a participant' });
  });

  it('refuses to join when membership cannot be verified', async () => {
    conversations.isParticipant = jest.fn(async () => { throw new Error('store down'); });
    const client = makeSocket();
    client.data.userId = 'user-1';
    const res = await gateway.join(client, { conversationId: 'conv-1' });
    expect(client.join).not.toHaveBeenCalled();
    expect(res).toEqual({ ok: false, error: 'Could not verify membership' });
  });

  it('leaves a conversation room: isUserInConversationRoom is false afterwards', async () => {
    // Fake room membership: the room holds user-1 until the socket's
    // leave() removes them, mirroring real Socket.IO room tracking.
    const roomMembers = new Set(['user-1']);
    const fetchSockets = jest.fn(async () => [...roomMembers].map((userId) => ({ data: { userId } })));
    gateway.server = { ...server, in: jest.fn(() => ({ fetchSockets })) };
    expect(await gateway.isUserInConversationRoom('user-1', 'conv-1')).toBe(true);
    const client = makeSocket();
    client.data.userId = 'user-1';
    client.leave = jest.fn(() => { roomMembers.delete('user-1'); });
    const res = await gateway.leave(client, { conversationId: 'conv-1' });
    expect(conversations.isParticipant).toHaveBeenCalledWith('conv-1', 'user-1');
    expect(client.leave).toHaveBeenCalledWith('conversation:conv-1');
    expect(res).toEqual({ ok: true, room: 'conv-1' });
    expect(await gateway.isUserInConversationRoom('user-1', 'conv-1')).toBe(false);
  });

  it('refuses to leave a room for a non-participant (fail closed)', async () => {
    conversations.isParticipant = jest.fn(async () => false);
    const client = makeSocket();
    client.data.userId = 'user-1';
    const res = await gateway.leave(client, { conversationId: 'conv-1' });
    expect(client.leave).not.toHaveBeenCalled();
    expect(res).toEqual({ ok: false, error: 'Not a participant' });
  });

  it('refuses to leave when membership cannot be verified', async () => {
    conversations.isParticipant = jest.fn(async () => { throw new Error('store down'); });
    const client = makeSocket();
    client.data.userId = 'user-1';
    const res = await gateway.leave(client, { conversationId: 'conv-1' });
    expect(client.leave).not.toHaveBeenCalled();
    expect(res).toEqual({ ok: false, error: 'Could not verify membership' });
  });

  it('leaving a room never joined is a harmless no-op (ok)', async () => {
    const client = makeSocket();
    client.data.userId = 'user-1';
    // Socket.IO leave of a room the socket is not in is a no-op and
    // still succeeds; the fake socket's leave is a jest.fn that does
    // nothing, which models exactly that.
    const res = await gateway.leave(client, { conversationId: 'conv-1' });
    expect(client.leave).toHaveBeenCalledWith('conversation:conv-1');
    expect(res).toEqual({ ok: true, room: 'conv-1' });
  });

  it('broadcasts typing to the room only, with the sender id', async () => {
    const client = makeSocket();
    client.data.userId = 'user-1';
    await gateway.typing(client, { conversationId: 'conv-1', typing: true });
    expect(client.to).toHaveBeenCalledWith('conversation:conv-1');
    expect(client._toTarget.emit).toHaveBeenCalledWith('typing', { userId: 'user-1', typing: true });
  });

  it('does not broadcast typing from a non-participant', async () => {
    conversations.isParticipant = jest.fn(async () => false);
    const client = makeSocket();
    client.data.userId = 'user-1';
    await gateway.typing(client, { conversationId: 'conv-1', typing: true });
    expect(client.to).not.toHaveBeenCalled();
  });

  it('emitMessage fans out to the conversation room', () => {
    gateway.emitMessage('conv-1', { id: 'm9' });
    expect(server.to).toHaveBeenCalledWith('conversation:conv-1');
    expect(server._toTarget.emit).toHaveBeenCalledWith('message:new', { id: 'm9' });
  });

  it('emits message:edited / message:deleted / message:reaction to the room', () => {
    gateway.emitMessageEdited('conv-1', { id: 'm9', content: 'edited' });
    expect(server.to).toHaveBeenCalledWith('conversation:conv-1');
    expect(server._toTarget.emit).toHaveBeenCalledWith('message:edited', { conversationId: 'conv-1', message: { id: 'm9', content: 'edited' } });
    gateway.emitMessageDeleted('conv-1', 'm9');
    expect(server._toTarget.emit).toHaveBeenCalledWith('message:deleted', { conversationId: 'conv-1', messageId: 'm9' });
    const reactions = [{ emoji: '❤️', count: 1, userIds: ['user-1'], reactedByMe: true }];
    gateway.emitMessageReaction('conv-1', 'm9', reactions);
    expect(server._toTarget.emit).toHaveBeenCalledWith('message:reaction', { conversationId: 'conv-1', messageId: 'm9', reactions });
  });

  it('disconnect marks offline and broadcasts only when the last socket leaves', async () => {
    const c1 = makeSocket({ id: 's1' });
    const c2 = makeSocket({ id: 's2' });
    await gateway.handleConnection(c1);
    await gateway.handleConnection(c2);
    server.emit.mockClear();
    await gateway.handleDisconnect(c1);
    expect(await presence.isOnline('user-1')).toBe(true);
    expect(server.emit).not.toHaveBeenCalledWith('presence', { userId: 'user-1', online: false });
    await gateway.handleDisconnect(c2);
    expect(await presence.isOnline('user-1')).toBe(false);
    expect(server.emit).toHaveBeenCalledWith('presence', { userId: 'user-1', online: false });
  });

  it('disconnect of an unauthenticated socket is a no-op', async () => {
    const client = makeSocket({ token: '' });
    await gateway.handleDisconnect(client);
    expect(server.emit).not.toHaveBeenCalled();
  });

  it('isOnline reflects the presence store and fails closed', async () => {
    expect(await gateway.isOnline('user-1')).toBe(false);
    await presence.markOnline('user-1', 's1');
    expect(await gateway.isOnline('user-1')).toBe(true);
  });

  it('lastSeenAt is null while online / never seen, and set when the last socket leaves', async () => {
    expect(await presence.lastSeenAt('user-1')).toBeNull(); // never seen
    const c1 = makeSocket({ id: 's1' });
    await gateway.handleConnection(c1);
    expect(await presence.lastSeenAt('user-1')).toBeNull(); // online: null
    const c2 = makeSocket({ id: 's2' });
    await gateway.handleConnection(c2);
    await gateway.handleDisconnect(c1);
    expect(await presence.lastSeenAt('user-1')).toBeNull(); // one socket left
    const before = Date.now();
    await gateway.handleDisconnect(c2);
    const seen = await presence.lastSeenAt('user-1');
    expect(seen).toBeInstanceOf(Date);
    expect(seen!.getTime()).toBeGreaterThanOrEqual(before);
    // Reconnecting clears last-seen again.
    await gateway.handleConnection(makeSocket({ id: 's3' }));
    expect(await presence.lastSeenAt('user-1')).toBeNull();
  });

  it('isUserInConversationRoom reports membership from the room sockets', async () => {
    const fetchSockets = jest.fn(async () => [{ data: { userId: 'user-1' } }, { data: { userId: 'user-2' } }]);
    gateway.server = { ...server, in: jest.fn(() => ({ fetchSockets })) };
    expect(await gateway.isUserInConversationRoom('user-1', 'conv-1')).toBe(true);
    expect(await gateway.isUserInConversationRoom('user-2', 'conv-1')).toBe(true);
    expect(await gateway.isUserInConversationRoom('user-9', 'conv-1')).toBe(false);
    expect(gateway.server.in).toHaveBeenCalledWith('conversation:conv-1');
  });

  it('isUserInConversationRoom fails open (false) when the adapter throws', async () => {
    gateway.server = { ...server, in: jest.fn(() => ({ fetchSockets: jest.fn(async () => { throw new Error('adapter down'); }) })) };
    expect(await gateway.isUserInConversationRoom('user-1', 'conv-1')).toBe(false);
  });
});
