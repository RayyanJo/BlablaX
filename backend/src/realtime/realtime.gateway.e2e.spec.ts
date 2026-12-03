/**
 * Realtime gateway — live Socket.IO transport test (Phase 9–10).
 *
 * Boots the REAL app (AppModule, in-memory stores) on an ephemeral
 * port and connects with a real socket.io-client. This is the test
 * the class-level spec cannot do: the actual handshake auth, room
 * join and typing broadcast over the wire.
 *
 * Covered here: no-token handshake rejected; bad-token handshake
 * rejected; valid token connects; two clients in one room see each
 * other's typing event; offline-queued messages are delivered on
 * reconnect (queued via MessagesService while the client is offline,
 * then drained on connect); a dolphin message sent while the
 * recipient is in the room arrives live as `message:new`.
 *
 * NOTE on flakiness: socket handshakes on this VM's shared CPU can be
 * slow; the spec uses explicit event promises with generous timeouts
 * and a 30 s Jest timeout (same as test-utils.ts).
 */
jest.setTimeout(30_000);
import { Test } from '@nestjs/testing';
import { INestApplication } from '@nestjs/common';
import { io, Socket } from 'socket.io-client';
import { AppModule } from '../app.module';
import { AuthService } from '../auth/auth.service';
import { MessagesService } from '../messages/messages.service';
import { ConversationsService } from '../conversations/conversations.service';
import { RealtimeGateway } from './realtime.gateway';
import { ConversationType } from '../conversations/dto';
import { MessageType } from '../messages/dto';

function waitFor<T>(fn: (resolve: (v: T) => void, reject: (e: Error) => void) => void, timeoutMs = 10_000): Promise<T> {
  return new Promise<T>((resolve, reject) => {
    const timer = setTimeout(() => reject(new Error('timed out waiting for socket event')), timeoutMs);
    fn(
      (v) => { clearTimeout(timer); resolve(v); },
      (e) => { clearTimeout(timer); reject(e); },
    );
  });
}

describe('RealtimeGateway (live Socket.IO)', () => {
  let app: INestApplication;
  let auth: AuthService;
  let messages: MessagesService;
  let convs: ConversationsService;
  let gateway: RealtimeGateway;
  let port: number;
  let sockets: Socket[] = [];

  beforeAll(async () => {
    const moduleRef = await Test.createTestingModule({ imports: [AppModule] }).compile();
    app = moduleRef.createNestApplication();
    app.setGlobalPrefix('api/v1');
    await app.init();
    await app.listen(0);
    port = (app.getHttpServer().address() as any).port;
    auth = app.get(AuthService);
    messages = app.get(MessagesService);
    convs = app.get(ConversationsService);
    gateway = app.get(RealtimeGateway);
  });

  afterAll(async () => {
    for (const s of sockets) { try { s.disconnect(); } catch { /* ignore */ } }
    await app.close();
  });

  afterEach(() => {
    for (const s of sockets) { try { s.disconnect(); } catch { /* ignore */ } }
    sockets = [];
  });

  function connect(token?: string): Socket {
    const s = io(`http://127.0.0.1:${port}`, {
      auth: token ? { token } : {},
      reconnection: false,
      transports: ['websocket'],
    });
    sockets.push(s);
    return s;
  }

  async function register(email: string): Promise<{ userId: string; token: string }> {
    const { user, tokens } = await auth.register(email, 'WS User', 'password123');
    return { userId: user.id, token: tokens.accessToken };
  }

  it('rejects a handshake with no token', async () => {
    const s = connect();
    await waitFor<void>((resolve, reject) => {
      s.on('connect_error', () => resolve());
      s.on('connect', () => reject(new Error('connected without a token')));
      s.on('disconnect', () => resolve());
    });
  });

  it('rejects a handshake with a bad token', async () => {
    const s = connect('not-a-jwt');
    await waitFor<void>((resolve, reject) => {
      s.on('connect_error', () => resolve());
      s.on('connect', () => reject(new Error('connected with a bad token')));
      s.on('disconnect', () => resolve());
    });
  });

  it('accepts a valid token, joins a room, and typing reaches the other client', async () => {
    const a = await register('ws-a@blablax.test');
    const b = await register('ws-b@blablax.test');
    const conv = await convs.create(a.userId, ConversationType.DM, [b.userId]);
    const sa = connect(a.token);
    const sb = connect(b.token);
    await waitFor<void>((resolve) => { sa.on('connect', () => resolve()); });
    await waitFor<void>((resolve) => { sb.on('connect', () => resolve()); });
    sa.emit('conversation:join', { conversationId: conv.id });
    sb.emit('conversation:join', { conversationId: conv.id });
    // Give the server a beat to process the joins, then type.
    await new Promise((r) => setTimeout(r, 300));
    const typing = waitFor<any>((resolve) => { sb.on('typing', (ev: any) => resolve(ev)); });
    sa.emit('typing', { conversationId: conv.id, typing: true });
    const ev = await typing;
    expect(ev.userId).toBe(a.userId);
    expect(ev.typing).toBe(true);
  });

  it('leaves a room over the wire: no longer reported as viewing the conversation', async () => {
    const a = await register('ws-e@blablax.test');
    const b = await register('ws-f@blablax.test');
    const conv = await convs.create(a.userId, ConversationType.DM, [b.userId]);
    const sa = connect(a.token);
    await waitFor<void>((resolve) => { sa.on('connect', () => resolve()); });
    sa.emit('conversation:join', { conversationId: conv.id });
    await new Promise((r) => setTimeout(r, 300));
    expect(await gateway.isUserInConversationRoom(a.userId, conv.id)).toBe(true);
    sa.emit('conversation:leave', { conversationId: conv.id });
    await new Promise((r) => setTimeout(r, 300));
    expect(await gateway.isUserInConversationRoom(a.userId, conv.id)).toBe(false);
  });

  it('delivers a dolphin live as message:new to the other client in the room', async () => {
    const a = await register('ws-g@blablax.test');
    const b = await register('ws-h@blablax.test');
    const conv = await convs.create(a.userId, ConversationType.DM, [b.userId]);
    const sa = connect(a.token);
    const sb = connect(b.token);
    await waitFor<void>((resolve) => { sa.on('connect', () => resolve()); });
    await waitFor<void>((resolve) => { sb.on('connect', () => resolve()); });
    sa.emit('conversation:join', { conversationId: conv.id });
    sb.emit('conversation:join', { conversationId: conv.id });
    // Give the server a beat to process the joins, then send the dolphin.
    await new Promise((r) => setTimeout(r, 300));
    const live = waitFor<any>((resolve) => { sb.on('message:new', (ev: any) => resolve(ev)); });
    const sent = await messages.send(conv.id, a.userId, MessageType.DOLPHIN, undefined, undefined, undefined, [a.userId, b.userId]);
    const ev = await live;
    expect(ev.id).toBe(sent.id);
    expect(ev.type).toBe('dolphin');
    expect(ev.content).toBeUndefined();
    expect(ev.mediaId).toBeUndefined();
  });

  it('delivers offline-queued messages on reconnect', async () => {
    const a = await register('ws-c@blablax.test');
    const b = await register('ws-d@blablax.test');
    const conv = await convs.create(a.userId, ConversationType.DM, [b.userId]);
    const msg = await messages.send(conv.id, a.userId, MessageType.TEXT, 'hello while offline', undefined, undefined, [a.userId, b.userId]);
    await messages.queueForOffline(b.userId, msg);
    const sb = connect(b.token);
    const offline = waitFor<any>((resolve) => { sb.on('messages:offline', (q: any) => resolve(q)); });
    await waitFor<void>((resolve) => { sb.on('connect', () => resolve()); });
    const queued = await offline;
    expect(Array.isArray(queued)).toBe(true);
    expect(queued.map((m: any) => m.id)).toContain(msg.id);
    // Drain is exactly-once: a second reconnect gets nothing queued.
    sb.disconnect();
    const sb2 = connect(b.token);
    await waitFor<void>((resolve) => { sb2.on('connect', () => resolve()); });
    await new Promise((r) => setTimeout(r, 300));
    expect(await messages.queuedForOffline(b.userId)).toBe(0);
  });
});
