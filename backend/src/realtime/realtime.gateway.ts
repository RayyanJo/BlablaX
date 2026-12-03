import { Logger } from '@nestjs/common';
import { ConnectedSocket, MessageBody, OnGatewayConnection, OnGatewayDisconnect, OnGatewayInit, SubscribeMessage, WebSocketGateway, WebSocketServer } from '@nestjs/websockets';
import { forwardRef, Inject } from '@nestjs/common';
import { Server, Socket } from 'socket.io';
import { JwtService } from '@nestjs/jwt';
import { ConfigService } from '@nestjs/config';
import { MessagesService } from '../messages/messages.service';
import { ConversationsService } from '../conversations/conversations.service';
import { PRESENCE_STORE } from '../database/repositories';
import type { PresenceStore } from '../database/presence-store';
import type { RealtimeEmitter } from './realtime-emitter';
/**
 * Realtime gateway (Socket.IO). Rooms: `conversation:<id>`. Auth: JWT in
 * `auth.token` on handshake; unauthenticated sockets are rejected.
 *
 * Presence lives in the injected PresenceStore: Redis (`blablax:presence:*`)
 * when REDIS_URL is set (shared across instances), otherwise the
 * clearly-labelled in-memory fallback (process-local, lost on restart).
 * Presence operations are best-effort: a Redis failure is logged and the
 * socket still connects/disconnects — presence is never faked from a
 * store that did not confirm it.
 * Offline queue: on connect, queued messages for that user are drained
 * from the MessagesService's OfflineQueueStore (Redis when configured)
 * and emitted once.
 */
@WebSocketGateway({
  cors: {
    // Same allow-list as HTTP CORS (CORS_ORIGINS env, localhost
    // default) — the previous `origin: true` accepted any origin.
    origin: (process.env.CORS_ORIGINS || 'http://localhost:3000').split(',').map((s) => s.trim()).filter(Boolean),
    credentials: true,
  },
})
export class RealtimeGateway implements OnGatewayConnection, OnGatewayDisconnect, OnGatewayInit, RealtimeEmitter {
  @WebSocketServer() server!: Server;
  private readonly logger = new Logger(RealtimeGateway.name);
  constructor(
    private readonly jwt: JwtService,
    private readonly config: ConfigService,
    // forwardRef: MessagesService injects the REALTIME_EMITTER token,
    // which this gateway provides — both sides of the cycle are deferred.
    @Inject(forwardRef(() => MessagesService)) private readonly messages: MessagesService,
    @Inject(PRESENCE_STORE) private readonly presence: PresenceStore,
    private readonly conversations: ConversationsService,
  ) {}
  /**
   * Handshake auth (Phase 9–10): the JWT is verified in a Socket.IO
   * middleware BEFORE the socket connects, so an unauthenticated
   * client gets `connect_error` and never observes a `connect`
   * event. handleConnection re-verifies as defence-in-depth (and is
   * what the class-level unit tests exercise with fake sockets,
   * which never pass through this middleware).
   */
  afterInit(server: Server) {
    server.use((socket: Socket, next: (err?: Error) => void) => {
      const token = (socket.handshake.auth?.token as string) || '';
      try {
        const payload = this.jwt.verify(token, { secret: this.config.get('jwt.accessSecret') });
        socket.data.userId = payload.sub;
        next();
      } catch {
        next(new Error('Authentication required'));
      }
    });
  }
  async handleConnection(client: Socket) {
    const token = (client.handshake.auth?.token as string) || '';
    try { const payload = this.jwt.verify(token, { secret: this.config.get('jwt.accessSecret') }); client.data.userId = payload.sub; } catch { this.logger.warn(`socket rejected: bad token`); client.disconnect(true); return; }
    const userId: string = client.data.userId;
    try { await this.presence.markOnline(userId, client.id); } catch (err) { this.logger.warn(`presence markOnline failed for ${userId}: ${(err as Error).message}`); }
    this.server.emit('presence', { userId, online: true });
    try {
      const queued = await this.messages.drainOfflineQueue(userId);
      if (queued.length) client.emit('messages:offline', queued);
    } catch (err) { this.logger.warn(`offline-queue drain failed for ${userId}: ${(err as Error).message}`); }
    this.logger.log(`user ${userId} connected (${client.id})`);
  }
  async handleDisconnect(client: Socket) {
    const userId: string | undefined = client.data.userId;
    if (!userId) return;
    try { await this.presence.markOffline(userId, client.id); } catch (err) { this.logger.warn(`presence markOffline failed for ${userId}: ${(err as Error).message}`); return; }
    let online = false;
    try { online = await this.presence.isOnline(userId); } catch (err) { this.logger.warn(`presence isOnline failed for ${userId}: ${(err as Error).message}`); }
    if (!online) this.server.emit('presence', { userId, online: false });
  }
  /**
   * Room join, membership-checked: a socket may only join a conversation
   * room when its authenticated user is a participant. Without this any
   * authenticated client could join any room by id and observe its live
   * events. A failed membership lookup also refuses the join (fail
   * closed) rather than letting a store outage leak a room.
   */
  @SubscribeMessage('conversation:join') async join(@ConnectedSocket() client: Socket, @MessageBody() data: { conversationId: string }) {
    const conversationId = data?.conversationId;
    if (!conversationId) return { ok: false, error: 'conversationId is required' };
    const userId: string | undefined = client.data.userId;
    if (!userId) return { ok: false, error: 'Not authenticated' };
    let member = false;
    try {
      member = await this.conversations.isParticipant(conversationId, userId);
    } catch (err) {
      this.logger.warn(`join membership check failed for ${conversationId}: ${(err as Error).message}`);
      return { ok: false, error: 'Could not verify membership' };
    }
    if (!member) return { ok: false, error: 'Not a participant' };
    client.join(`conversation:${conversationId}`);
    return { ok: true, room: conversationId };
  }
  /**
   * Room leave, membership-checked like join. Without this a socket
   * that once opened a conversation stays in room
   * `conversation:<id>` until disconnect, so
   * isUserInConversationRoom keeps reporting "viewing" and the push
   * suppression in MessagesService.notifyPush keeps dropping that
   * user's pushes forever. Leaving a room the socket never joined
   * is a harmless no-op (Socket.IO leave of a non-member room), so
   * it returns ok. A failed membership lookup refuses the leave
   * (fail closed), like join.
   */
  @SubscribeMessage('conversation:leave') async leave(@ConnectedSocket() client: Socket, @MessageBody() data: { conversationId: string }) {
    const conversationId = data?.conversationId;
    if (!conversationId) return { ok: false, error: 'conversationId is required' };
    const userId: string | undefined = client.data.userId;
    if (!userId) return { ok: false, error: 'Not authenticated' };
    let member = false;
    try {
      member = await this.conversations.isParticipant(conversationId, userId);
    } catch (err) {
      this.logger.warn(`leave membership check failed for ${conversationId}: ${(err as Error).message}`);
      return { ok: false, error: 'Could not verify membership' };
    }
    if (!member) return { ok: false, error: 'Not a participant' };
    client.leave(`conversation:${conversationId}`);
    return { ok: true, room: conversationId };
  }
  @SubscribeMessage('typing') async typing(@ConnectedSocket() client: Socket, @MessageBody() data: { conversationId: string; typing: boolean }) {
    const conversationId = data?.conversationId;
    if (!conversationId) return;
    const userId: string | undefined = client.data.userId;
    if (!userId) return;
    // Same membership rule as join: only participants may broadcast
    // typing into a room (a non-member cannot join the room to hear it,
    // and must not be able to speak into it either).
    let member = false;
    try {
      member = await this.conversations.isParticipant(conversationId, userId);
    } catch {
      return;
    }
    if (!member) return;
    client.to(`conversation:${conversationId}`).emit('typing', { userId, typing: data.typing });
  }
  emitMessage(conversationId: string, message: unknown) { this.server.to(`conversation:${conversationId}`).emit('message:new', message); }
  emitMessageEdited(conversationId: string, message: unknown) { this.server.to(`conversation:${conversationId}`).emit('message:edited', { conversationId, message }); }
  emitMessageDeleted(conversationId: string, messageId: string) { this.server.to(`conversation:${conversationId}`).emit('message:deleted', { conversationId, messageId }); }
  emitMessageReaction(conversationId: string, messageId: string, reactions: unknown) { this.server.to(`conversation:${conversationId}`).emit('message:reaction', { conversationId, messageId, reactions }); }
  /**
   * Is the user currently viewing this conversation? A socket is in
   * the room only after the membership-checked `conversation:join`,
   * so presence here means the chat is open on one of their devices
   * and the live `message:new` event already shows the message.
   * Fail-open (false on any error): the push trigger then notifies
   * as normal — a lookup failure must never swallow a notification.
   */
  async isUserInConversationRoom(userId: string, conversationId: string): Promise<boolean> {
    try {
      const sockets = await this.server.in(`conversation:${conversationId}`).fetchSockets();
      return sockets.some((s) => (s.data as { userId?: string } | undefined)?.userId === userId);
    } catch (err) {
      this.logger.warn(`room membership check failed for ${conversationId}: ${(err as Error).message}`);
      return false;
    }
  }
  async isOnline(userId: string): Promise<boolean> {
    try { return await this.presence.isOnline(userId); } catch (err) { this.logger.warn(`presence isOnline failed for ${userId}: ${(err as Error).message}`); return false; }
  }
}
