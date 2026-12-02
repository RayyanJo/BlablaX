/**
 * BlablaX — Realtime emitter (Phase 1 batch A).
 *
 * The narrow interface MessagesService uses to fan live message events
 * out to Socket.IO rooms. It lives in its own file on purpose: the
 * gateway imports MessagesService, so if the service imported the
 * gateway class directly the two modules would form a value-level
 * import cycle (and the gateway's `design:paramtypes` metadata would
 * resolve MessagesService to undefined, breaking DI). Instead the
 * RealtimeModule provides this token with `useExisting: RealtimeGateway`
 * and MessagesService injects the token (@Optional — unit tests and
 * non-realtime contexts run without it).
 */
export const REALTIME_EMITTER = 'REALTIME_EMITTER';

export interface RealtimeEmitter {
  /** `message:new` — a message was sent. Payload is the enriched message object. */
  emitMessage(conversationId: string, message: unknown): void;
  /** `message:edited` — payload {conversationId, message}. */
  emitMessageEdited(conversationId: string, message: unknown): void;
  /** `message:deleted` — payload {conversationId, messageId}. */
  emitMessageDeleted(conversationId: string, messageId: string): void;
  /** `message:reaction` — payload {conversationId, messageId, reactions}. */
  emitMessageReaction(conversationId: string, messageId: string, reactions: unknown): void;
}
