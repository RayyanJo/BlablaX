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
import type { Story, StoryMediaType } from '../stories/stories.service';
import type { PushPlatform, PushProviderName } from '../notifications/notifications.service';

export const USER_REPOSITORY = 'USER_REPOSITORY';
export const CONVERSATION_REPOSITORY = 'CONVERSATION_REPOSITORY';
export const MESSAGE_REPOSITORY = 'MESSAGE_REPOSITORY';
export const SESSION_REPOSITORY = 'SESSION_REPOSITORY';
export const MEDIA_REPOSITORY = 'MEDIA_REPOSITORY';
/** Stories (Phase 1 batch B, migration 008): 24h ephemeral stories. */
export const STORY_REPOSITORY = 'STORY_REPOSITORY';
/** Push devices (Step 4 follow-up): registered FCM/APNs device tokens. */
export const PUSH_DEVICE_REPOSITORY = 'PUSH_DEVICE_REPOSITORY';
/** Starred messages (2026-12-03): one row per (user, message). */
export const STARRED_REPOSITORY = 'STARRED_REPOSITORY';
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
  /**
   * The user whose stored avatar references this media asset
   * (`avatar_url = 'media:<assetId>'` — see MediaService.AVATAR_MEDIA_PREFIX).
   * Used by GET /media/:id/url: any authenticated user may view an avatar,
   * so a referenced asset is downloadable by anyone. Undefined when no
   * user references the asset.
   */
  findByAvatarMediaId(mediaAssetId: string): Promise<UserRecord | undefined>;
  setRole(id: string, role: UserRole): Promise<UserRecord | undefined>;
  setBanned(id: string, banned: boolean): Promise<UserRecord | undefined>;
  /** Subscription plan (free/plus/pro/business/enterprise); unknown names are rejected by the service. */
  setPlan(id: string, plan: string): Promise<UserRecord | undefined>;
  block(blockerId: string, targetUserId: string, reason?: string): Promise<BlockRecord>;
  isBlocked(a: string, b: string): Promise<boolean>;
  /** Blocks the caller created, newest first (GET /users/blocked). */
  listBlocked(blockerId: string): Promise<BlockRecord[]>;
  /** Remove one block; true when a row was deleted, false when there was nothing to unblock. */
  unblock(blockerId: string, targetUserId: string): Promise<boolean>;
  report(reporterId: string, targetUserId: string, reason: string): Promise<ReportRecord>;
  listReports(): Promise<ReportRecord[]>;
  /** Mark a report reviewed/actioned; undefined when the report does not exist. */
  resolveReport(id: string, status: 'reviewed' | 'actioned'): Promise<ReportRecord | undefined>;
}

export interface ConversationRepository {
  create(input: { createdBy: string; type: ConversationType; title?: string; participants: Participant[] }): Promise<Conversation>;
  get(id: string): Promise<Conversation | undefined>;
  /**
   * The 1:1 DM between two users, if one exists: type 'dm' with EXACTLY
   * those two participants. A group (or channel) containing the same
   * two users is never returned. Undefined when no such DM exists.
   * Used by the idempotent create-or-get DM endpoint (QR add-friend).
   */
  findDmByParticipants(userIdA: string, userIdB: string): Promise<Conversation | undefined>;
  listForUser(userId: string): Promise<Conversation[]>;
  isParticipant(id: string, userId: string): Promise<boolean>;
  addParticipant(id: string, userId: string, role: Participant['role']): Promise<Conversation | undefined>;
  /**
   * Remove one participant (leave / owner removal). Undefined when the
   * conversation does not exist; removing a non-participant is a no-op
   * that still returns the conversation.
   */
  removeParticipant(id: string, userId: string): Promise<Conversation | undefined>;
  /**
   * Change one participant's role (owner transfer on leave / owner
   * promotion-demotion). Undefined when the conversation does not
   * exist; a non-participant target leaves the conversation unchanged.
   */
  setParticipantRole(id: string, userId: string, role: Participant['role']): Promise<Conversation | undefined>;
  /** Set the conversation (group) picture reference (`avatar_url`, same `media:<id>` convention as users). Undefined when the conversation does not exist. */
  setAvatar(id: string, avatarUrl: string): Promise<Conversation | undefined>;
  /** The conversation whose stored avatar references this media asset (see findByAvatarMediaId on UserRepository). */
  findByAvatarMediaId(mediaAssetId: string): Promise<Conversation | undefined>;
  /** Set the disappearing-message timer (null = off). Undefined when the conversation does not exist. */
  setDisappearingSeconds(id: string, seconds: number | null): Promise<Conversation | undefined>;
  /** All conversations with a timer switched on (for the expiry sweeper). */
  listDisappearingTimers(): Promise<Array<{ conversationId: string; seconds: number }>>;
  /**
   * Per-user archive (conversation_archives table — archive is per-user,
   * never a column on the shared conversation row). setArchived upserts
   * the row when archived=true and deletes it when false.
   */
  setArchived(userId: string, conversationId: string, archived: boolean): Promise<void>;
  isArchived(userId: string, conversationId: string): Promise<boolean>;
  /** Conversation ids the user has archived, most recently archived first. */
  listArchivedForUser(userId: string): Promise<string[]>;
  /**
   * Auto-unarchive hook: drop every archive row for this conversation
   * EXCEPT the sender's, so a new message brings the conversation back
   * for its recipients but not for the sender.
   */
  clearArchivedForConversationExcept(conversationId: string, exceptUserId: string): Promise<void>;
  /** Mute / unmute a conversation for ONE participant (migration 012 `muted` flag). Undefined when the conversation does not exist. */
  setMuted(conversationId: string, userId: string, muted: boolean): Promise<Conversation | undefined>;
  /**
   * Hard-delete a conversation row (DELETE /conversations/:id). The
   * participants, messages and archive rows cascade (FK ON DELETE
   * CASCADE) — the conversation is gone for EVERY participant, not
   * just the caller. True when a row was deleted.
   */
  deleteConversation(id: string): Promise<boolean>;
  /**
   * Advance one participant's last-read watermark (migration 012
   * `last_read_at`) — only forward, never back (GREATEST). The
   * watermark is the created_at of the newest message the user has
   * seen; messages after it are unread for them.
   */
  setLastRead(conversationId: string, userId: string, at: Date): Promise<void>;
  /** Every conversation the user participates in -> their watermark (null = never read). */
  lastReadForUser(userId: string): Promise<Map<string, Date | null>>;
}

/**
 * Cursor for message-history paging (fix #5): the (created_at, id) of
 * the anchor message. A page returns messages strictly older than the
 * anchor, so paging never skips or repeats a row even when several
 * messages share a created_at. The tiebreak within a created_at is
 * implementation-defined but deterministic — Pg uses the id, the
 * in-memory repo uses insertion order — and each implementation applies
 * the same order to both the filter and the sort.
 */
export interface MessageCursor { id: string; createdAt: Date; }

export interface MessageRepository {
  create(input: { conversationId: string; senderId: string; type: MessageType; content?: string; mediaId?: string; replyToId?: string; /** @AI citations grounding this reply (migration 012 `citations` JSONB); stored verbatim. */ citations?: Array<{ messageId: string; content: string }> }): Promise<Message>;
  findById(id: string): Promise<Message | undefined>;
  /**
   * The (first) message carrying this media asset, if any. Used by
   * GET /media/:id/url: a caller who participates in that message's
   * conversation may download the asset. Undefined when no message
   * references the asset (e.g. an unattached upload).
   */
  findByMediaId(mediaAssetId: string): Promise<Message | undefined>;
  /**
   * Message history, latest-first paging (fix #5 — the old oldest-first
   * `ORDER BY created_at ASC LIMIT N` hid every message past the first
   * N once a conversation grew past the page size).
   *
   * - No `before`: the LATEST `limit` non-deleted messages.
   * - With `before` (the anchor's {id, createdAt}, resolved by the
   *   service from the message id the client passes): the `limit`
   *   messages immediately before the anchor (exclusive).
   * - Either way the returned page is in CHRONOLOGICAL order (oldest
   *   first within the page), so existing rendering is unchanged.
   *   The client pages backwards with the oldest id it already has.
   */
  list(conversationId: string, limit: number, before?: MessageCursor): Promise<Message[]>;
  /**
   * Latest NON-deleted message per conversation id. Conversations with
   * no surviving message are absent from the map — the caller renders
   * `lastMessage: null` for those. Used by the conversation list so
   * each tile can show a preview + time without an N+1 history fetch.
   */
  latestForConversations(conversationIds: string[]): Promise<Map<string, Message>>;
  /**
   * Unread counts for one user across many conversations (GET
   * /conversations `unreadCount`). Counts non-deleted messages from
   * OTHER senders created after the user's last-read watermark for
   * that conversation (all of them when the watermark is null =
   * never read). Conversations with zero unread are absent from the
   * map. The Pg implementation reads the watermark from
   * conversation_participants directly (the map is for the in-memory
   * fallback, which has no cross-repository access).
   */
  countUnreadForUser(userId: string, conversationIds: string[], lastReadAt: Map<string, Date | null>): Promise<Map<string, number>>;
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

/** One starred message: the message row plus when this user starred it. */
export interface StarredMessage {
  message: Message;
  starredAt: Date;
}

/** Stories (Phase 1 batch B, migration 008): 24h ephemeral stories. */
export interface StoryRepository {
  create(input: { userId: string; mediaAssetId: string; mediaType: StoryMediaType; caption?: string; expiresAt: Date }): Promise<Story>;
  findById(id: string): Promise<Story | undefined>;
  /** The story using this media asset, if any (used by GET /media/:id/url). */
  findByMediaAssetId(mediaAssetId: string): Promise<Story | undefined>;
  /** All unexpired stories (expires_at > now), newest first. */
  listUnexpired(now: Date): Promise<Story[]>;
  /** The user's unexpired stories, newest first. */
  listUnexpiredForUser(userId: string, now: Date): Promise<Story[]>;
  /** Hard delete (the media asset itself stays). False when the story does not exist. */
  delete(id: string): Promise<boolean>;
}

export interface StarredMessageRepository {
  /**
   * Toggle one user's star on one message: inserts the row when absent,
   * deletes it when present. Returns true when the message is now
   * starred, false when the star was removed.
   */
  toggleStar(userId: string, messageId: string, conversationId: string): Promise<boolean>;
  isStarred(userId: string, messageId: string): Promise<boolean>;
  /** Batch star state for many messages in one call (list enrichment). */
  starredIdsFor(userId: string, messageIds: string[]): Promise<Map<string, boolean>>;
  /**
   * The user's starred messages, newest starred first. Only non-deleted
   * messages (deleted_at IS NULL). `q` filters by message content
   * (case-insensitive substring; Pg also matches the normalised
   * content_normalized column from migration 002). `total` counts all
   * matching stars before limit/offset are applied.
   */
  listStarred(userId: string, opts: { limit: number; offset: number; q?: string }): Promise<{ items: StarredMessage[]; total: number }>;
  /** Remove every star on a message (called on silent delete). */
  removeStarsForMessage(messageId: string): Promise<void>;
}
