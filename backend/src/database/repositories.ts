/**
 * BlablaX — Persistence layer (Phase 3–4): repository interfaces + DI tokens.
 *
 * Every repository has TWO implementations:
 *  - `Pg*` (src/database/pg-repositories.ts) — real Postgres, used ONLY
 *    when `DATABASE_URL` is set (see DatabaseModule).
 *  - `InMemory*` (src/database/in-memory-repositories.ts) — clearly-labelled
 *    fallback used when no `DATABASE_URL` is set. Data does NOT survive a
 *    restart in that mode; main.ts logs a loud warning at boot.
 *
 * Services own business rules and exceptions (NotFound/Forbidden/...);
 * repositories are dumb persistence: they return `undefined` for a missing
 * row instead of throwing, and never invent data.
 */
import type { UserRecord, BlockRecord, ReportRecord, PrivacySettings, UserRole } from '../users/users.service';
import type { Conversation, Participant } from '../conversations/conversations.service';
import type { Message, MessageReaction } from '../messages/messages.service';
import type { MessageType } from '../messages/dto';
import type { ConversationType } from '../conversations/dto';
import type { SessionRecord } from '../auth/auth.service';
import type { MediaAsset, Attachment, MediaType } from '../media/media.service';
import type { PushPlatform, PushProviderName } from '../notifications/notifications.service';

export const USER_REPOSITORY = 'USER_REPOSITORY';
export const CONVERSATION_REPOSITORY = 'CONVERSATION_REPOSITORY';
export const MESSAGE_REPOSITORY = 'MESSAGE_REPOSITORY';
export const SESSION_REPOSITORY = 'SESSION_REPOSITORY';
export const MEDIA_REPOSITORY = 'MEDIA_REPOSITORY';
/** Push devices (Step 4 follow-up): registered FCM/APNs device tokens. */
export const PUSH_DEVICE_REPOSITORY = 'PUSH_DEVICE_REPOSITORY';
/** Presence + offline-queue stores (Redis when REDIS_URL is set, in-memory otherwise). */
export const PRESENCE_STORE = 'PRESENCE_STORE';
export const OFFLINE_QUEUE_STORE = 'OFFLINE_QUEUE_STORE';

export interface UserRepository {
  create(data: { email: string; displayName: string; passwordHash?: string | null; googleId?: string; provider?: string }): Promise<UserRecord>;
  findByEmail(email: string): Promise<UserRecord | undefined>;
  /** Find by the Google `sub` (google_id). Undefined when never linked. */
  findByGoogleId(googleId: string): Promise<UserRecord | undefined>;
  /** Link a Google identity to an existing account (sets google_id + provider). */
  linkGoogleId(id: string, googleId: string): Promise<UserRecord | undefined>;
  findById(id: string): Promise<UserRecord | undefined>;
  list(): Promise<UserRecord[]>;
  /** Case-insensitive match on email / displayName (Pg: ILIKE). */
  search(query: string): Promise<UserRecord[]>;
  updateProfile(id: string, patch: Partial<Pick<UserRecord, 'displayName' | 'bio' | 'avatarUrl'>>): Promise<UserRecord | undefined>;
  updatePrivacy(id: string, patch: Partial<PrivacySettings>): Promise<PrivacySettings | undefined>;
  setRole(id: string, role: UserRole): Promise<UserRecord | undefined>;
  setBanned(id: string, banned: boolean): Promise<UserRecord | undefined>;
  /** Subscription plan (free/plus/pro/business/enterprise); unknown names are rejected by the service. */
  setPlan(id: string, plan: string): Promise<UserRecord | undefined>;
  block(blockerId: string, targetUserId: string, reason?: string): Promise<BlockRecord>;
  isBlocked(a: string, b: string): Promise<boolean>;
  report(reporterId: string, targetUserId: string, reason: string): Promise<ReportRecord>;
  listReports(): Promise<ReportRecord[]>;
  /** Mark a report reviewed/actioned; undefined when the report does not exist. */
  resolveReport(id: string, status: 'reviewed' | 'actioned'): Promise<ReportRecord | undefined>;
}

export interface ConversationRepository {
  create(input: { createdBy: string; type: ConversationType; title?: string; participants: Participant[] }): Promise<Conversation>;
  get(id: string): Promise<Conversation | undefined>;
  listForUser(userId: string): Promise<Conversation[]>;
  isParticipant(id: string, userId: string): Promise<boolean>;
  addParticipant(id: string, userId: string, role: Participant['role']): Promise<Conversation | undefined>;
  /** Set the disappearing-message timer (null = off). Undefined when the conversation does not exist. */
  setDisappearingSeconds(id: string, seconds: number | null): Promise<Conversation | undefined>;
  /** All conversations with a timer switched on (for the expiry sweeper). */
  listDisappearingTimers(): Promise<Array<{ conversationId: string; seconds: number }>>;
}

export interface MessageRepository {
  create(input: { conversationId: string; senderId: string; type: MessageType; content?: string; mediaId?: string; replyToId?: string }): Promise<Message>;
  findById(id: string): Promise<Message | undefined>;
  list(conversationId: string, limit: number): Promise<Message[]>;
  /**
   * Latest NON-deleted message per conversation id. Conversations with
   * no surviving message are absent from the map — the caller renders
   * `lastMessage: null` for those. Used by the conversation list so
   * each tile can show a preview + time without an N+1 history fetch.
   */
  latestForConversations(conversationIds: string[]): Promise<Map<string, Message>>;
  updateContent(id: string, content: string): Promise<Message | undefined>;
  softDelete(id: string): Promise<Message | undefined>;
  addReader(id: string, userId: string): Promise<Message | undefined>;
  /**
   * Toggle one emoji reaction by one user on one message: inserts the
   * row when absent, deletes it when present. Returns the message's
   * grouped reactions afterwards (same shape as reactionsFor).
   */
  toggleReaction(messageId: string, userId: string, emoji: string): Promise<MessageReaction[]>;
  /** Grouped reactions for one message, oldest emoji-group first: [{emoji, count, userIds}]. */
  reactionsFor(messageId: string): Promise<MessageReaction[]>;
  /** Grouped reactions for many messages in one call (list enrichment). */
  reactionsForMany(messageIds: string[]): Promise<Map<string, MessageReaction[]>>;
  /**
   * Silently soft-delete (deleted_at + content NULL) up to `limit`
   * messages in one conversation created at or before `cutoff`
   * (disappearing-message expiry). Returns how many were deleted.
   */
  deleteExpiredForConversation(conversationId: string, cutoff: Date, limit: number): Promise<number>;
  /**
   * Full-text search over message content, scoped to the given
   * conversation ids (the service passes only conversations the caller
   * participates in — the repository never searches outside that set).
   * Both implementations normalise Arabic first (see
   * `messages/arabic-normalize.ts`) and rank: exact normalised matches
   * first, then trigram-similar matches. Pg ranks with `ts_rank` +
   * `similarity()` over the `content_normalized` column created by
   * migration 002 (`pg_trgm` + GIN); in-memory ranks with the same
   * trigram Dice coefficient.
   */
  search(query: string, conversationIds: string[], limit: number): Promise<Message[]>;
}

export interface SessionRepository {
  create(session: SessionRecord): Promise<SessionRecord>;
  findById(id: string): Promise<SessionRecord | undefined>;
  deleteById(id: string): Promise<boolean>;
  listByUser(userId: string): Promise<SessionRecord[]>;
}

export interface MediaRepository {
  create(input: { s3Key: string; ownerId: string; mimeType: string; fileName: string; fileSizeBytes: number; mediaType: MediaType }): Promise<MediaAsset>;
  findById(id: string): Promise<MediaAsset | undefined>;
  findByS3Key(s3Key: string): Promise<MediaAsset | undefined>;
  listByOwner(ownerId: string): Promise<MediaAsset[]>;
  markReady(id: string): Promise<MediaAsset | undefined>;
  markFailed(id: string): Promise<MediaAsset | undefined>;
  softDelete(id: string): Promise<MediaAsset | undefined>;
  attachToMessage(messageId: string, mediaAssetId: string, position?: number): Promise<Attachment>;
  listAttachments(messageId: string): Promise<Attachment[]>;
}

export interface StoredPushDevice {
  userId: string;
  deviceId: string;
  platform: PushPlatform;
  provider: PushProviderName;
  /**
   * AES-256-GCM ciphertext of the raw push token (packed
   * `base64(iv):base64(tag):base64(data)` — see push-token-crypto.ts).
   * The raw token is NEVER stored in plaintext and NEVER returned.
   */
  tokenCiphertext: string;
  /** SHA-256 hex of the raw token — for dedup / change detection without decrypting. */
  tokenHash: string;
  registeredAt: string;
}

export interface PushDeviceRepository {
  /** Upsert by (userId, deviceId): re-registering a device replaces its token. */
  upsert(device: StoredPushDevice): Promise<StoredPushDevice>;
  listByUser(userId: string): Promise<StoredPushDevice[]>;
  delete(userId: string, deviceId: string): Promise<boolean>;
}
