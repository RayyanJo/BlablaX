/**
 * BlablaX — Postgres repository implementations (Phase 3–4).
 *
 * Real persistence against migrations/001_init.sql. All queries are
 * parameterised; no query is faked. A repository only constructs a query —
 * if Postgres is unreachable the pg driver throws (connection refused /
 * timeout) and the caller sees a real error, never a fabricated success.
 * Instances are created ONLY when `DATABASE_URL` is set (DatabaseModule);
 * constructing one does not open a connection (the pool is lazy).
 *
 * Schema notes (see BUILD_STATUS.md Phase 3–4 for the full list):
 *  - `users.email` is CITEXT, so `findByEmail` is case-insensitive here
 *    (the in-memory fallback is case-sensitive — documented divergence).
 *  - `ai_usage` in 001_init.sql is the Phase 1 simplification of the
 *    `usage_records` billing table in DATABASE_SCHEMA.md §9.43; the extra
 *    `agent_id` / `conversation_id` / `request_id` columns were added to
 *    001 so PgUsageStore is lossless. `totalTokens` is derived
 *    (prompt + completion) — it is not a stored column.
 */
import type { Pool, PoolClient } from 'pg';
import { v4 as uuid } from 'uuid';
import { normalizeArabicText } from '../messages/arabic-normalize';
import type { UserRecord, BlockRecord, ReportRecord, PrivacySettings, UserRole } from '../users/users.service';
import type { Conversation, Participant } from '../conversations/conversations.service';
import type { Message, MessageReaction } from '../messages/messages.service';
import type { SessionRecord } from '../auth/auth.service';
import type { MediaAsset, Attachment, MediaType } from '../media/media.service';
import type { UserRepository, ConversationRepository, MessageRepository, MessageCursor, SessionRepository, MediaRepository, PushDeviceRepository, StoredPushDevice, StarredMessageRepository, StarredMessage, StoryRepository } from './repositories';
import type { Story } from '../stories/stories.service';
import type { UsageStore, UsageRecord } from '../ai/usage.service';
import type { ImageGenerationStore, ImageGenerationRecord } from '../ai/image-generation.service';

/* ---------- row mappers (snake_case -> camelCase) ---------- */

function toUser(row: any): UserRecord {
  return { id: row.id, email: row.email, displayName: row.display_name, bio: row.bio ?? undefined, avatarUrl: row.avatar_url ?? undefined, role: row.role, plan: row.plan ?? 'free', passwordHash: row.password_hash ?? null, privacy: row.privacy, createdAt: row.created_at, banned: row.banned, googleId: row.google_id ?? undefined, provider: row.provider ?? 'email' };
}
function toBlock(row: any): BlockRecord {
  return { id: row.id, blockerId: row.blocker_id, targetUserId: row.target_user_id, reason: row.reason ?? undefined, createdAt: row.created_at };
}
function toReport(row: any): ReportRecord {
  return { id: row.id, reporterId: row.reporter_id, targetUserId: row.target_user_id, reason: row.reason, createdAt: row.created_at, status: row.status };
}
function toConversation(row: any, participants: Participant[]): Conversation {
  return { id: row.id, type: row.type, title: row.title ?? undefined, participants, createdBy: row.created_by, createdAt: row.created_at, disappearingSeconds: row.disappearing_seconds ?? null, avatarUrl: row.avatar_url ?? undefined };
}
function toMessage(row: any): Message {
  return { id: row.id, conversationId: row.conversation_id, senderId: row.sender_id, type: row.type, content: row.content ?? undefined, mediaId: row.media_id ?? undefined, replyToId: row.reply_to_id ?? undefined, createdAt: row.created_at, editedAt: row.edited_at ?? undefined, deletedAt: row.deleted_at ?? undefined, readBy: row.read_by ?? [], isE2eeEncrypted: row.is_e2ee_encrypted ?? false, citations: Array.isArray(row.citations) ? row.citations : undefined };
}
function toSession(row: any): SessionRecord {
  return { id: row.id, userId: row.user_id, device: row.device ?? undefined, userAgent: row.user_agent ?? undefined, ip: row.ip_address ?? undefined, createdAt: row.created_at, lastSeenAt: row.last_seen_at, refreshTokenHash: row.refresh_token_hash };
}
function toMediaAsset(row: any): MediaAsset {
  return { id: row.id, s3Key: row.s3_key, s3Etag: row.s3_etag ?? undefined, ownerId: row.owner_id, mediaType: row.media_type, mimeType: row.mime_type, fileName: row.file_name ?? undefined, fileSizeBytes: Number(row.file_size_bytes), widthPx: row.width_px ?? undefined, heightPx: row.height_px ?? undefined, durationMs: row.duration_ms ?? undefined, thumbnailS3Key: row.thumbnail_s3_key ?? undefined, isE2eeEncrypted: row.is_e2ee_encrypted, status: row.status, deletedAt: row.deleted_at ?? undefined, createdAt: row.created_at, updatedAt: row.updated_at };
}
function toAttachment(row: any): Attachment {
  return { id: row.id, messageId: row.message_id, mediaAssetId: row.media_asset_id, position: row.position, caption: row.caption ?? undefined, createdAt: row.created_at };
}
function toUsage(row: any): UsageRecord {
  const prompt = Number(row.prompt_tokens); const completion = Number(row.completion_tokens);
  return { id: row.id, userId: row.user_id, agentId: row.agent_id ?? null, conversationId: row.conversation_id ?? null, provider: row.provider, model: row.model, promptTokens: prompt, completionTokens: completion, totalTokens: prompt + completion, estimatedCostUsd: parseFloat(row.estimated_cost_usd ?? '0'), requestId: row.request_id ?? undefined, createdAt: row.created_at };
}
function toStory(row: any): Story {
  return { id: row.id, userId: row.user_id, mediaAssetId: row.media_asset_id, mediaType: row.media_type, caption: row.caption ?? undefined, createdAt: row.created_at, expiresAt: row.expires_at };
}
function toImageGeneration(row: any): ImageGenerationRecord {
  return { id: row.id, userId: row.user_id, mediaAssetId: row.media_asset_id, createdAt: row.created_at };
}

async function withTx<T>(pool: Pool, fn: (client: PoolClient) => Promise<T>): Promise<T> {
  const client = await pool.connect();
  try { await client.query('BEGIN'); const out = await fn(client); await client.query('COMMIT'); return out; }
  catch (err) { await client.query('ROLLBACK'); throw err; }
  finally { client.release(); }
}

export class PgUserRepository implements UserRepository {
  constructor(private readonly pool: Pool) {}
  async create(data: { email: string; displayName: string; passwordHash?: string | null; googleId?: string; provider?: string }): Promise<UserRecord> {
    const { rows } = await this.pool.query('INSERT INTO users (email, display_name, password_hash, google_id, provider) VALUES ($1, $2, $3, $4, $5) RETURNING *', [data.email, data.displayName, data.passwordHash ?? null, data.googleId ?? null, data.provider ?? 'email']);
    return toUser(rows[0]);
  }
  async findByEmail(email: string): Promise<UserRecord | undefined> {
    const { rows } = await this.pool.query('SELECT * FROM users WHERE email = $1', [email]);
    return rows[0] ? toUser(rows[0]) : undefined;
  }
  async findByGoogleId(googleId: string): Promise<UserRecord | undefined> {
    const { rows } = await this.pool.query('SELECT * FROM users WHERE google_id = $1', [googleId]);
    return rows[0] ? toUser(rows[0]) : undefined;
  }
  async linkGoogleId(id: string, googleId: string): Promise<UserRecord | undefined> {
    const { rows } = await this.pool.query("UPDATE users SET google_id = $1, provider = 'google', updated_at = now() WHERE id = $2 RETURNING *", [googleId, id]);
    return rows[0] ? toUser(rows[0]) : undefined;
  }
  async findById(id: string): Promise<UserRecord | undefined> {
    const { rows } = await this.pool.query('SELECT * FROM users WHERE id = $1', [id]);
    return rows[0] ? toUser(rows[0]) : undefined;
  }
  async findByAvatarMediaId(mediaAssetId: string): Promise<UserRecord | undefined> {
    const { rows } = await this.pool.query('SELECT * FROM users WHERE avatar_url = $1 LIMIT 1', [`media:${mediaAssetId}`]);
    return rows[0] ? toUser(rows[0]) : undefined;
  }
  async list(): Promise<UserRecord[]> {
    const { rows } = await this.pool.query('SELECT * FROM users ORDER BY created_at ASC');
    return rows.map(toUser);
  }
  async search(query: string): Promise<UserRecord[]> {
    // Parameterised ILIKE; the % wildcards are part of the bound value, not the SQL text.
    const pattern = `%${query.trim()}%`;
    const { rows } = await this.pool.query('SELECT * FROM users WHERE email ILIKE $1 OR display_name ILIKE $1 ORDER BY created_at ASC', [pattern]);
    return rows.map(toUser);
  }
  async updateProfile(id: string, patch: Partial<Pick<UserRecord, 'displayName' | 'bio' | 'avatarUrl'>>): Promise<UserRecord | undefined> {
    const sets: string[] = []; const vals: unknown[] = [];
    if (patch.displayName !== undefined) { vals.push(patch.displayName); sets.push(`display_name = $${vals.length}`); }
    if (patch.bio !== undefined) { vals.push(patch.bio); sets.push(`bio = $${vals.length}`); }
    if (patch.avatarUrl !== undefined) { vals.push(patch.avatarUrl); sets.push(`avatar_url = $${vals.length}`); }
    if (sets.length === 0) return this.findById(id);
    vals.push(id);
    const { rows } = await this.pool.query(`UPDATE users SET ${sets.join(', ')}, updated_at = now() WHERE id = $${vals.length} RETURNING *`, vals);
    return rows[0] ? toUser(rows[0]) : undefined;
  }
  async updatePrivacy(id: string, patch: Partial<PrivacySettings>): Promise<PrivacySettings | undefined> {
    const { rows } = await this.pool.query('UPDATE users SET privacy = privacy || $1::jsonb, updated_at = now() WHERE id = $2 RETURNING privacy', [JSON.stringify(patch), id]);
    return rows[0]?.privacy;
  }
  async setRole(id: string, role: UserRole): Promise<UserRecord | undefined> {
    const { rows } = await this.pool.query('UPDATE users SET role = $1, updated_at = now() WHERE id = $2 RETURNING *', [role, id]);
    return rows[0] ? toUser(rows[0]) : undefined;
  }
  async setBanned(id: string, banned: boolean): Promise<UserRecord | undefined> {
    const { rows } = await this.pool.query('UPDATE users SET banned = $1, updated_at = now() WHERE id = $2 RETURNING *', [banned, id]);
    return rows[0] ? toUser(rows[0]) : undefined;
  }
  async setPlan(id: string, plan: string): Promise<UserRecord | undefined> {
    const { rows } = await this.pool.query('UPDATE users SET plan = $1, updated_at = now() WHERE id = $2 RETURNING *', [plan, id]);
    return rows[0] ? toUser(rows[0]) : undefined;
  }
  async block(blockerId: string, targetUserId: string, reason?: string): Promise<BlockRecord> {
    const { rows } = await this.pool.query(
      'INSERT INTO blocks (blocker_id, target_user_id, reason) VALUES ($1, $2, $3) ON CONFLICT (blocker_id, target_user_id) DO NOTHING RETURNING *',
      [blockerId, targetUserId, reason ?? null],
    );
    if (rows[0]) return toBlock(rows[0]);
    const existing = await this.pool.query('SELECT * FROM blocks WHERE blocker_id = $1 AND target_user_id = $2', [blockerId, targetUserId]);
    return toBlock(existing.rows[0]);
  }
  async isBlocked(a: string, b: string): Promise<boolean> {
    const { rows } = await this.pool.query('SELECT 1 FROM blocks WHERE (blocker_id = $1 AND target_user_id = $2) OR (blocker_id = $2 AND target_user_id = $1) LIMIT 1', [a, b]);
    return rows.length > 0;
  }
  async listBlocked(blockerId: string): Promise<BlockRecord[]> {
    const { rows } = await this.pool.query('SELECT * FROM blocks WHERE blocker_id = $1 ORDER BY created_at DESC', [blockerId]);
    return rows.map(toBlock);
  }
  async unblock(blockerId: string, targetUserId: string): Promise<boolean> {
    const { rowCount } = await this.pool.query('DELETE FROM blocks WHERE blocker_id = $1 AND target_user_id = $2', [blockerId, targetUserId]);
    return (rowCount ?? 0) > 0;
  }
  async report(reporterId: string, targetUserId: string, reason: string): Promise<ReportRecord> {
    const { rows } = await this.pool.query('INSERT INTO reports (reporter_id, target_user_id, reason) VALUES ($1, $2, $3) RETURNING *', [reporterId, targetUserId, reason]);
    return toReport(rows[0]);
  }
  async listReports(): Promise<ReportRecord[]> {
    const { rows } = await this.pool.query('SELECT * FROM reports ORDER BY created_at ASC');
    return rows.map(toReport);
  }
  async resolveReport(id: string, status: 'reviewed' | 'actioned'): Promise<ReportRecord | undefined> {
    const { rows } = await this.pool.query('UPDATE reports SET status = $1 WHERE id = $2 RETURNING *', [status, id]);
    return rows[0] ? toReport(rows[0]) : undefined;
  }
}

export class PgConversationRepository implements ConversationRepository {
  constructor(private readonly pool: Pool) {}
  async create(input: { createdBy: string; type: Conversation['type']; title?: string; participants: Participant[] }): Promise<Conversation> {
    const id = uuid();
    await withTx(this.pool, async (client) => {
      await client.query('INSERT INTO conversations (id, type, title, created_by) VALUES ($1, $2, $3, $4)', [id, input.type, input.title ?? null, input.createdBy]);
      for (const p of input.participants) {
        await client.query('INSERT INTO conversation_participants (conversation_id, user_id, role, joined_at) VALUES ($1, $2, $3, $4)', [id, p.userId, p.role, p.joinedAt]);
      }
    });
    return { id, type: input.type, title: input.title, participants: [...input.participants], createdBy: input.createdBy, createdAt: new Date(), disappearingSeconds: null };
  }
  private async loadParticipants(conversationId: string): Promise<Participant[]> {
    const { rows } = await this.pool.query('SELECT user_id, role, joined_at, muted FROM conversation_participants WHERE conversation_id = $1 ORDER BY joined_at ASC', [conversationId]);
    return rows.map((r: any) => ({ userId: r.user_id, role: r.role, joinedAt: r.joined_at, muted: r.muted ?? false }));
  }
  async get(id: string): Promise<Conversation | undefined> {
    const { rows } = await this.pool.query('SELECT * FROM conversations WHERE id = $1', [id]);
    if (!rows[0]) return undefined;
    return toConversation(rows[0], await this.loadParticipants(id));
  }
  async findDmByParticipants(userIdA: string, userIdB: string): Promise<Conversation | undefined> {
    // Type 'dm' + exactly these two participants: both must be present
    // and nobody else may be (a group with the same pair must not match).
    const { rows } = await this.pool.query(
      `SELECT c.* FROM conversations c WHERE c.type = 'dm'
        AND EXISTS (SELECT 1 FROM conversation_participants p WHERE p.conversation_id = c.id AND p.user_id = $1)
        AND EXISTS (SELECT 1 FROM conversation_participants p WHERE p.conversation_id = c.id AND p.user_id = $2)
        AND NOT EXISTS (SELECT 1 FROM conversation_participants p WHERE p.conversation_id = c.id AND p.user_id NOT IN ($1, $2))
        LIMIT 1`,
      [userIdA, userIdB],
    );
    if (!rows[0]) return undefined;
    return toConversation(rows[0], await this.loadParticipants(rows[0].id));
  }
  async listForUser(userId: string): Promise<Conversation[]> {
    const { rows } = await this.pool.query(
      'SELECT c.* FROM conversations c JOIN conversation_participants p ON p.conversation_id = c.id WHERE p.user_id = $1 ORDER BY c.created_at ASC',
      [userId],
    );
    return Promise.all(rows.map(async (r: any) => toConversation(r, await this.loadParticipants(r.id))));
  }
  async isParticipant(id: string, userId: string): Promise<boolean> {
    const { rows } = await this.pool.query('SELECT 1 FROM conversation_participants WHERE conversation_id = $1 AND user_id = $2 LIMIT 1', [id, userId]);
    return rows.length > 0;
  }
  async addParticipant(id: string, userId: string, role: Participant['role']): Promise<Conversation | undefined> {
    await this.pool.query(
      'INSERT INTO conversation_participants (conversation_id, user_id, role) VALUES ($1, $2, $3) ON CONFLICT (conversation_id, user_id) DO NOTHING',
      [id, userId, role],
    );
    return this.get(id);
  }
  async removeParticipant(id: string, userId: string): Promise<Conversation | undefined> {
    await this.pool.query('DELETE FROM conversation_participants WHERE conversation_id = $1 AND user_id = $2', [id, userId]);
    return this.get(id);
  }
  async setParticipantRole(id: string, userId: string, role: Participant['role']): Promise<Conversation | undefined> {
    await this.pool.query('UPDATE conversation_participants SET role = $1 WHERE conversation_id = $2 AND user_id = $3', [role, id, userId]);
    return this.get(id);
  }
  async setAvatar(id: string, avatarUrl: string): Promise<Conversation | undefined> {
    const { rows } = await this.pool.query('UPDATE conversations SET avatar_url = $1 WHERE id = $2 RETURNING *', [avatarUrl, id]);
    if (!rows[0]) return undefined;
    return toConversation(rows[0], await this.loadParticipants(id));
  }
  async findByAvatarMediaId(mediaAssetId: string): Promise<Conversation | undefined> {
    const { rows } = await this.pool.query('SELECT * FROM conversations WHERE avatar_url = $1 LIMIT 1', [`media:${mediaAssetId}`]);
    if (!rows[0]) return undefined;
    return toConversation(rows[0], await this.loadParticipants(rows[0].id));
  }
  async setDisappearingSeconds(id: string, seconds: number | null): Promise<Conversation | undefined> {
    const { rows } = await this.pool.query('UPDATE conversations SET disappearing_seconds = $1 WHERE id = $2 RETURNING *', [seconds, id]);
    if (!rows[0]) return undefined;
    return toConversation(rows[0], await this.loadParticipants(id));
  }
  async listDisappearingTimers(): Promise<Array<{ conversationId: string; seconds: number }>> {
    const { rows } = await this.pool.query('SELECT id, disappearing_seconds FROM conversations WHERE disappearing_seconds IS NOT NULL');
    return rows.map((r: any) => ({ conversationId: r.id, seconds: Number(r.disappearing_seconds) }));
  }
  async setArchived(userId: string, conversationId: string, archived: boolean): Promise<void> {
    if (archived) {
      await this.pool.query(
        'INSERT INTO conversation_archives (user_id, conversation_id) VALUES ($1, $2) ON CONFLICT (user_id, conversation_id) DO NOTHING',
        [userId, conversationId],
      );
    } else {
      await this.pool.query('DELETE FROM conversation_archives WHERE user_id = $1 AND conversation_id = $2', [userId, conversationId]);
    }
  }
  async isArchived(userId: string, conversationId: string): Promise<boolean> {
    const { rows } = await this.pool.query('SELECT 1 FROM conversation_archives WHERE user_id = $1 AND conversation_id = $2 LIMIT 1', [userId, conversationId]);
    return rows.length > 0;
  }
  async listArchivedForUser(userId: string): Promise<string[]> {
    const { rows } = await this.pool.query('SELECT conversation_id FROM conversation_archives WHERE user_id = $1 ORDER BY archived_at DESC', [userId]);
    return rows.map((r: any) => r.conversation_id as string);
  }
  async clearArchivedForConversationExcept(conversationId: string, exceptUserId: string): Promise<void> {
    await this.pool.query('DELETE FROM conversation_archives WHERE conversation_id = $1 AND user_id <> $2', [conversationId, exceptUserId]);
  }
  async setMuted(conversationId: string, userId: string, muted: boolean): Promise<Conversation | undefined> {
    await this.pool.query('UPDATE conversation_participants SET muted = $1 WHERE conversation_id = $2 AND user_id = $3', [muted, conversationId, userId]);
    return this.get(conversationId);
  }
  async deleteConversation(id: string): Promise<boolean> {
    // Participants, messages and archive rows cascade (FK ON DELETE
    // CASCADE in 001_init.sql / 006_starred_archive.sql).
    const { rowCount } = await this.pool.query('DELETE FROM conversations WHERE id = $1', [id]);
    return (rowCount ?? 0) > 0;
  }
  async setLastRead(conversationId: string, userId: string, at: Date): Promise<void> {
    // Only forward, never back: a stale page fetch must not regress a
    // watermark a newer fetch already advanced.
    await this.pool.query(
      "UPDATE conversation_participants SET last_read_at = GREATEST(COALESCE(last_read_at, '-infinity'::timestamptz), $3) WHERE conversation_id = $1 AND user_id = $2",
      [conversationId, userId, at],
    );
  }
  async lastReadForUser(userId: string): Promise<Map<string, Date | null>> {
    const { rows } = await this.pool.query('SELECT conversation_id, last_read_at FROM conversation_participants WHERE user_id = $1', [userId]);
    return new Map(rows.map((r: any) => [r.conversation_id as string, (r.last_read_at as Date | null) ?? null]));
  }
}

export class PgMessageRepository implements MessageRepository {
  constructor(private readonly pool: Pool) {}
  async create(input: { conversationId: string; senderId: string; type: Message['type']; content?: string; mediaId?: string; replyToId?: string; citations?: Array<{ messageId: string; content: string }> }): Promise<Message> {
    const { rows } = await this.pool.query(
      'INSERT INTO messages (conversation_id, sender_id, type, content, media_id, reply_to_id, citations) VALUES ($1, $2, $3, $4, $5, $6, $7) RETURNING *',
      [input.conversationId, input.senderId, input.type, input.content ?? null, input.mediaId ?? null, input.replyToId ?? null, input.citations ? JSON.stringify(input.citations) : null],
    );
    return toMessage(rows[0]);
  }
  async findById(id: string): Promise<Message | undefined> {
    const { rows } = await this.pool.query('SELECT * FROM messages WHERE id = $1', [id]);
    return rows[0] ? toMessage(rows[0]) : undefined;
  }
  async findByMediaId(mediaAssetId: string): Promise<Message | undefined> {
    const { rows } = await this.pool.query('SELECT * FROM messages WHERE media_id = $1 ORDER BY created_at ASC LIMIT 1', [mediaAssetId]);
    return rows[0] ? toMessage(rows[0]) : undefined;
  }
  async list(conversationId: string, limit: number, before?: MessageCursor): Promise<Message[]> {
    // Latest-first paging (fix #5): take the newest N in (created_at,
    // id) DESC order, then reverse so the page itself is chronological.
    // With a cursor, only rows strictly older than the anchor qualify.
    const params: unknown[] = [conversationId, limit];
    let cursorClause = '';
    if (before) {
      params.push(before.createdAt, before.id);
      cursorClause = ' AND (created_at, id) < ($3::timestamptz, $4::uuid)';
    }
    const { rows } = await this.pool.query(
      `SELECT * FROM messages WHERE conversation_id = $1 AND deleted_at IS NULL${cursorClause} ORDER BY created_at DESC, id DESC LIMIT $2`,
      params,
    );
    return rows.map(toMessage).reverse();
  }
  async latestForConversations(conversationIds: string[]): Promise<Map<string, Message>> {
    const out = new Map<string, Message>();
    if (conversationIds.length === 0) return out;
    // DISTINCT ON keeps one row per conversation: the newest surviving
    // message (deleted_at IS NULL skips silent-deleted rows, so the
    // previous non-deleted message is the preview instead).
    const { rows } = await this.pool.query(
      `SELECT DISTINCT ON (conversation_id) * FROM messages
        WHERE conversation_id = ANY($1) AND deleted_at IS NULL
        ORDER BY conversation_id, created_at DESC, id DESC`,
      [conversationIds],
    );
    for (const row of rows as any[]) out.set(row.conversation_id, toMessage(row));
    return out;
  }
  async countUnreadForUser(userId: string, conversationIds: string[], _lastReadAt: Map<string, Date | null>): Promise<Map<string, number>> {
    const out = new Map<string, number>();
    if (conversationIds.length === 0) return out;
    // The watermark is read from conversation_participants directly
    // (always fresh); the passed map is only for the in-memory
    // fallback, which cannot join across repositories.
    const { rows } = await this.pool.query(
      `SELECT m.conversation_id AS cid, COUNT(*)::int AS n FROM messages m
         JOIN conversation_participants p ON p.conversation_id = m.conversation_id AND p.user_id = $1
        WHERE m.conversation_id = ANY($2) AND m.deleted_at IS NULL AND m.sender_id <> $1
          AND (p.last_read_at IS NULL OR m.created_at > p.last_read_at)
        GROUP BY m.conversation_id`,
      [userId, conversationIds],
    );
    for (const r of rows as any[]) out.set(r.cid as string, Number(r.n));
    return out;
  }
  async updateContent(id: string, content: string): Promise<Message | undefined> {
    const { rows } = await this.pool.query('UPDATE messages SET content = $1, edited_at = now() WHERE id = $2 RETURNING *', [content, id]);
    return rows[0] ? toMessage(rows[0]) : undefined;
  }
  async softDelete(id: string): Promise<Message | undefined> {
    const { rows } = await this.pool.query('UPDATE messages SET deleted_at = now(), content = NULL WHERE id = $1 RETURNING *', [id]);
    return rows[0] ? toMessage(rows[0]) : undefined;
  }
  async addReader(id: string, userId: string): Promise<Message | undefined> {
    const { rows } = await this.pool.query(
      "UPDATE messages SET read_by = array_append(read_by, $1) WHERE id = $2 AND NOT (read_by @> ARRAY[$1]::uuid[]) RETURNING *",
      [userId, id],
    );
    if (rows[0]) return toMessage(rows[0]);
    return this.findById(id);
  }
  async toggleReaction(messageId: string, userId: string, emoji: string): Promise<MessageReaction[]> {
    // Toggle atomically: insert when absent, delete when present.
    await withTx(this.pool, async (client) => {
      const { rows } = await client.query('SELECT 1 FROM message_reactions WHERE message_id = $1 AND user_id = $2 AND emoji = $3', [messageId, userId, emoji]);
      if (rows.length > 0) await client.query('DELETE FROM message_reactions WHERE message_id = $1 AND user_id = $2 AND emoji = $3', [messageId, userId, emoji]);
      else await client.query('INSERT INTO message_reactions (message_id, user_id, emoji) VALUES ($1, $2, $3)', [messageId, userId, emoji]);
    });
    return this.reactionsFor(messageId);
  }
  async reactionsFor(messageId: string): Promise<MessageReaction[]> {
    const { rows } = await this.pool.query(
      `SELECT emoji, COUNT(*)::int AS count, array_agg(user_id ORDER BY created_at ASC) AS user_ids
         FROM message_reactions WHERE message_id = $1 GROUP BY emoji ORDER BY MIN(created_at) ASC`,
      [messageId],
    );
    return rows.map((r: any) => ({ emoji: r.emoji, count: Number(r.count), userIds: r.user_ids ?? [] }));
  }
  async reactionsForMany(messageIds: string[]): Promise<Map<string, MessageReaction[]>> {
    const out = new Map<string, MessageReaction[]>();
    if (messageIds.length === 0) return out;
    const { rows } = await this.pool.query(
      `SELECT message_id, emoji, COUNT(*)::int AS count, array_agg(user_id ORDER BY created_at ASC) AS user_ids
         FROM message_reactions WHERE message_id = ANY($1) GROUP BY message_id, emoji ORDER BY message_id, MIN(created_at) ASC`,
      [messageIds],
    );
    for (const r of rows as any[]) {
      const list = out.get(r.message_id) ?? [];
      list.push({ emoji: r.emoji, count: Number(r.count), userIds: r.user_ids ?? [] });
      out.set(r.message_id, list);
    }
    return out;
  }
  async deleteExpiredForConversation(conversationId: string, cutoff: Date, limit: number): Promise<number> {
    // Same silent soft-delete as a manual delete (deleted_at + content
    // NULL, no tombstone). The inner SELECT bounds the batch; the
    // outer UPDATE applies it.
    const { rowCount } = await this.pool.query(
      `UPDATE messages SET deleted_at = now(), content = NULL WHERE id IN (
         SELECT id FROM messages WHERE conversation_id = $1 AND deleted_at IS NULL AND created_at <= $2 ORDER BY created_at ASC LIMIT $3
       )`,
      [conversationId, cutoff, limit],
    );
    return rowCount ?? 0;
  }
  async search(query: string, conversationIds: string[], limit: number): Promise<Message[]> {
    const normalized = normalizeArabicText(query);
    if (!normalized || conversationIds.length === 0) return [];
    // Ranked search over the normalised column (migration 002 adds
    // `content_normalized`, the pg_trgm extension and the GIN indexes;
    // this query fails on a database where 002 has not been applied —
    // that is intentional: it must never silently fall back to ILIKE).
    // `plainto_tsquery('simple', ...)` needs no language dictionary:
    // Arabic has no Postgres text-search dictionary, so 'simple' (no
    // stemming, no stop-words) is the correct configuration here.
    // The % wildcards are part of the bound parameter, never SQL text.
    const { rows } = await this.pool.query(
      `SELECT * FROM messages
        WHERE conversation_id = ANY($2)
          AND deleted_at IS NULL
          AND (
            content_normalized ILIKE $1
            OR similarity(content_normalized, $3) > 0.3
          )
        ORDER BY
          ts_rank(to_tsvector('simple', COALESCE(content_normalized, '')), plainto_tsquery('simple', $3)) DESC,
          similarity(content_normalized, $3) DESC,
          created_at DESC
        LIMIT $4`,
      [`%${normalized}%`, conversationIds, normalized, limit],
    );
    return rows.map(toMessage);
  }
}

export class PgSessionRepository implements SessionRepository {
  constructor(private readonly pool: Pool) {}
  async create(session: SessionRecord): Promise<SessionRecord> {
    const { rows } = await this.pool.query(
      'INSERT INTO sessions (id, user_id, device, user_agent, ip_address, refresh_token_hash, created_at, last_seen_at) VALUES ($1, $2, $3, $4, $5, $6, $7, $8) RETURNING *',
      [session.id, session.userId, session.device ?? null, session.userAgent ?? null, session.ip ?? null, session.refreshTokenHash, session.createdAt, session.lastSeenAt],
    );
    return toSession(rows[0]);
  }
  async findById(id: string): Promise<SessionRecord | undefined> {
    const { rows } = await this.pool.query('SELECT * FROM sessions WHERE id = $1', [id]);
    return rows[0] ? toSession(rows[0]) : undefined;
  }
  async deleteById(id: string): Promise<boolean> {
    const { rowCount } = await this.pool.query('DELETE FROM sessions WHERE id = $1', [id]);
    return (rowCount ?? 0) > 0;
  }
  async listByUser(userId: string): Promise<SessionRecord[]> {
    const { rows } = await this.pool.query('SELECT * FROM sessions WHERE user_id = $1 ORDER BY created_at DESC', [userId]);
    return rows.map(toSession);
  }
}

export class PgMediaRepository implements MediaRepository {
  constructor(private readonly pool: Pool) {}
  async create(input: { s3Key: string; ownerId: string; mimeType: string; fileName: string; fileSizeBytes: number; mediaType: MediaType }): Promise<MediaAsset> {
    const { rows } = await this.pool.query(
      "INSERT INTO media_assets (s3_key, owner_id, media_type, mime_type, file_name, file_size_bytes, status) VALUES ($1, $2, $3, $4, $5, $6, 'uploading') RETURNING *",
      [input.s3Key, input.ownerId, input.mediaType, input.mimeType, input.fileName, input.fileSizeBytes],
    );
    return toMediaAsset(rows[0]);
  }
  async findById(id: string): Promise<MediaAsset | undefined> {
    const { rows } = await this.pool.query('SELECT * FROM media_assets WHERE id = $1', [id]);
    return rows[0] ? toMediaAsset(rows[0]) : undefined;
  }
  async findByS3Key(s3Key: string): Promise<MediaAsset | undefined> {
    const { rows } = await this.pool.query('SELECT * FROM media_assets WHERE s3_key = $1', [s3Key]);
    return rows[0] ? toMediaAsset(rows[0]) : undefined;
  }
  async listByOwner(ownerId: string): Promise<MediaAsset[]> {
    const { rows } = await this.pool.query('SELECT * FROM media_assets WHERE owner_id = $1 AND deleted_at IS NULL ORDER BY created_at DESC', [ownerId]);
    return rows.map(toMediaAsset);
  }
  private async setStatus(id: string, status: string): Promise<MediaAsset | undefined> {
    const { rows } = await this.pool.query('UPDATE media_assets SET status = $1, updated_at = now() WHERE id = $2 RETURNING *', [status, id]);
    return rows[0] ? toMediaAsset(rows[0]) : undefined;
  }
  async markReady(id: string): Promise<MediaAsset | undefined> { return this.setStatus(id, 'ready'); }
  async markFailed(id: string): Promise<MediaAsset | undefined> { return this.setStatus(id, 'failed'); }
  async softDelete(id: string): Promise<MediaAsset | undefined> {
    const { rows } = await this.pool.query("UPDATE media_assets SET status = 'deleted', deleted_at = now(), updated_at = now() WHERE id = $1 RETURNING *", [id]);
    return rows[0] ? toMediaAsset(rows[0]) : undefined;
  }
  async attachToMessage(messageId: string, mediaAssetId: string, position = 0): Promise<Attachment> {
    const { rows } = await this.pool.query(
      'INSERT INTO attachments (message_id, media_asset_id, position) VALUES ($1, $2, $3) RETURNING *',
      [messageId, mediaAssetId, position],
    );
    return toAttachment(rows[0]);
  }
  async listAttachments(messageId: string): Promise<Attachment[]> {
    const { rows } = await this.pool.query('SELECT * FROM attachments WHERE message_id = $1 ORDER BY position ASC', [messageId]);
    return rows.map(toAttachment);
  }
}

/**
 * Postgres UsageStore for the AI gateway (table `ai_usage`).
 * Added in Phase 3–4 without changing any adapter behaviour: UsageService
 * keeps the same interface; only the store behind it changes when
 * DATABASE_URL is set. `agent_id` / `conversation_id` / `request_id` are
 * stored in the extra nullable columns added to 001_init.sql in this phase.
 */
export class PgUsageStore implements UsageStore {
  constructor(private readonly pool: Pool) {}

  async record(record: Omit<UsageRecord, 'id' | 'createdAt'>): Promise<UsageRecord> {
    const { rows } = await this.pool.query(
      'INSERT INTO ai_usage (user_id, agent_id, conversation_id, provider, model, prompt_tokens, completion_tokens, estimated_cost_usd, request_id) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9) RETURNING *',
      [record.userId, record.agentId ?? null, record.conversationId ?? null, record.provider, record.model, record.promptTokens, record.completionTokens, record.estimatedCostUsd, record.requestId ?? null],
    );
    return toUsage(rows[0]);
  }

  async sumForUser(userId: string, from: Date, to: Date) { return this.sum('user_id = $1', [userId, from, to]); }
  async sumForAgent(agentId: string, from: Date, to: Date) { return this.sum('agent_id = $1', [agentId, from, to]); }
  async sumAll(from: Date, to: Date) { return this.sum('TRUE', [from, to]); }

  async listAll(): Promise<UsageRecord[]> {
    const { rows } = await this.pool.query('SELECT * FROM ai_usage ORDER BY created_at ASC');
    return rows.map(toUsage);
  }

  private async sum(where: string, params: unknown[]) {
    const { rows } = await this.pool.query(
      `SELECT COALESCE(SUM(prompt_tokens + completion_tokens), 0)::bigint AS tokens, COALESCE(SUM(estimated_cost_usd), 0) AS cost, COUNT(*)::bigint AS n FROM ai_usage WHERE ${where} AND created_at >= $${params.length - 1} AND created_at <= $${params.length}`,
      params,
    );
    return { totalTokens: Number(rows[0].tokens), estimatedCostUsd: parseFloat(rows[0].cost ?? '0'), requestCount: Number(rows[0].n) };
  }
}

/**
 * Postgres ImageGenerationStore for free AI image generation
 * (table `ai_image_generations`, migration 009). Counts a user's
 * generations since a timestamp (the quota window start) and records
 * one row per successful generation.
 */
export class PgImageGenerationStore implements ImageGenerationStore {
  constructor(private readonly pool: Pool) {}

  async countSince(userId: string, from: Date): Promise<number> {
    const { rows } = await this.pool.query(
      'SELECT COUNT(*)::bigint AS n FROM ai_image_generations WHERE user_id = $1 AND created_at >= $2',
      [userId, from],
    );
    return Number(rows[0]?.n ?? 0);
  }

  async record(userId: string, mediaAssetId: string): Promise<ImageGenerationRecord> {
    const { rows } = await this.pool.query(
      'INSERT INTO ai_image_generations (user_id, media_asset_id) VALUES ($1, $2) RETURNING *',
      [userId, mediaAssetId],
    );
    return toImageGeneration(rows[0]);
  }
}

function toPushDevice(row: any): StoredPushDevice {
  return {
    userId: row.user_id,
    deviceId: row.device_id,
    platform: row.platform,
    provider: row.provider,
    tokenCiphertext: row.token_ciphertext,
    tokenHash: row.token_hash,
    registeredAt: row.registered_at instanceof Date ? row.registered_at.toISOString() : row.registered_at,
  };
}

export class PgPushDeviceRepository implements PushDeviceRepository {
  constructor(private readonly pool: Pool) {}
  async upsert(device: StoredPushDevice): Promise<StoredPushDevice> {
    const { rows } = await this.pool.query(
      `INSERT INTO push_devices (user_id, device_id, platform, provider, token_ciphertext, token_hash, registered_at, updated_at)
       VALUES ($1, $2, $3, $4, $5, $6, $7, now())
       ON CONFLICT (user_id, device_id) DO UPDATE
         SET platform = EXCLUDED.platform, provider = EXCLUDED.provider,
             token_ciphertext = EXCLUDED.token_ciphertext, token_hash = EXCLUDED.token_hash,
             registered_at = EXCLUDED.registered_at, updated_at = now()
       RETURNING *`,
      [device.userId, device.deviceId, device.platform, device.provider, device.tokenCiphertext, device.tokenHash, device.registeredAt],
    );
    return toPushDevice(rows[0]);
  }
  async listByUser(userId: string): Promise<StoredPushDevice[]> {
    const { rows } = await this.pool.query('SELECT * FROM push_devices WHERE user_id = $1 ORDER BY registered_at ASC', [userId]);
    return rows.map(toPushDevice);
  }
  async delete(userId: string, deviceId: string): Promise<boolean> {
    const { rowCount } = await this.pool.query('DELETE FROM push_devices WHERE user_id = $1 AND device_id = $2', [userId, deviceId]);
    return (rowCount ?? 0) > 0;
  }
}

/**
 * Postgres StarredMessageRepository (migration 006).
 *
 * listStarred joins starred_messages to messages so a silently-deleted
 * message (deleted_at IS NULL filter) never appears in the starred
 * list, and its content is never surfaced. The `q` filter matches the
 * raw content (ILIKE) and the normalised content_normalized column
 * (migration 002) so Arabic hamza/alef variants match.
 */
export class PgStarredMessageRepository implements StarredMessageRepository {
  constructor(private readonly pool: Pool) {}
  async toggleStar(userId: string, messageId: string, conversationId: string): Promise<boolean> {
    return withTx(this.pool, async (client) => {
      const { rows } = await client.query('SELECT 1 FROM starred_messages WHERE user_id = $1 AND message_id = $2', [userId, messageId]);
      if (rows.length > 0) {
        await client.query('DELETE FROM starred_messages WHERE user_id = $1 AND message_id = $2', [userId, messageId]);
        return false;
      }
      await client.query('INSERT INTO starred_messages (user_id, message_id, conversation_id) VALUES ($1, $2, $3)', [userId, messageId, conversationId]);
      return true;
    });
  }
  async isStarred(userId: string, messageId: string): Promise<boolean> {
    const { rows } = await this.pool.query('SELECT 1 FROM starred_messages WHERE user_id = $1 AND message_id = $2 LIMIT 1', [userId, messageId]);
    return rows.length > 0;
  }
  async starredIdsFor(userId: string, messageIds: string[]): Promise<Map<string, boolean>> {
    const out = new Map<string, boolean>();
    if (messageIds.length === 0) return out;
    const { rows } = await this.pool.query('SELECT message_id FROM starred_messages WHERE user_id = $1 AND message_id = ANY($2)', [userId, messageIds]);
    for (const r of rows as any[]) out.set(r.message_id as string, true);
    return out;
  }
  async listStarred(userId: string, opts: { limit: number; offset: number; q?: string }): Promise<{ items: StarredMessage[]; total: number }> {
    const q = (opts.q ?? '').trim();
    const pattern = `%${q}%`;
    const normalizedPattern = `%${normalizeArabicText(q)}%`;
    const where = q
      ? `s.user_id = $1 AND m.deleted_at IS NULL AND (m.content ILIKE $2 OR m.content_normalized ILIKE $3)`
      : `s.user_id = $1 AND m.deleted_at IS NULL`;
    const params: unknown[] = q ? [userId, pattern, normalizedPattern] : [userId];
    const { rows } = await this.pool.query(
      `SELECT m.*, s.starred_at FROM starred_messages s JOIN messages m ON m.id = s.message_id
        WHERE ${where} ORDER BY s.starred_at DESC, s.message_id DESC LIMIT $${params.length + 1} OFFSET $${params.length + 2}`,
      [...params, opts.limit, opts.offset],
    );
    const countParams: unknown[] = q ? [userId, pattern, normalizedPattern] : [userId];
    const counted = await this.pool.query(
      `SELECT COUNT(*)::int AS n FROM starred_messages s JOIN messages m ON m.id = s.message_id WHERE ${where}`,
      countParams,
    );
    return {
      items: rows.map((r: any) => ({ message: toMessage(r), starredAt: r.starred_at as Date })),
      total: Number(counted.rows[0]?.n ?? 0),
    };
  }
  async removeStarsForMessage(messageId: string): Promise<void> {
    await this.pool.query('DELETE FROM starred_messages WHERE message_id = $1', [messageId]);
  }
}

/** Postgres StoryRepository (migration 008). Expiry is filtered at read time (expires_at > now) — no sweeper. */
export class PgStoryRepository implements StoryRepository {
  constructor(private readonly pool: Pool) {}
  async create(input: { userId: string; mediaAssetId: string; mediaType: Story['mediaType']; caption?: string; expiresAt: Date }): Promise<Story> {
    const { rows } = await this.pool.query(
      'INSERT INTO stories (user_id, media_asset_id, media_type, caption, expires_at) VALUES ($1, $2, $3, $4, $5) RETURNING *',
      [input.userId, input.mediaAssetId, input.mediaType, input.caption ?? null, input.expiresAt],
    );
    return toStory(rows[0]);
  }
  async findById(id: string): Promise<Story | undefined> {
    const { rows } = await this.pool.query('SELECT * FROM stories WHERE id = $1', [id]);
    return rows[0] ? toStory(rows[0]) : undefined;
  }
  async findByMediaAssetId(mediaAssetId: string): Promise<Story | undefined> {
    const { rows } = await this.pool.query('SELECT * FROM stories WHERE media_asset_id = $1 ORDER BY created_at DESC LIMIT 1', [mediaAssetId]);
    return rows[0] ? toStory(rows[0]) : undefined;
  }
  async listUnexpired(now: Date): Promise<Story[]> {
    const { rows } = await this.pool.query('SELECT * FROM stories WHERE expires_at > $1 ORDER BY created_at DESC', [now]);
    return rows.map(toStory);
  }
  async listUnexpiredForUser(userId: string, now: Date): Promise<Story[]> {
    const { rows } = await this.pool.query('SELECT * FROM stories WHERE user_id = $1 AND expires_at > $2 ORDER BY created_at DESC', [userId, now]);
    return rows.map(toStory);
  }
  async delete(id: string): Promise<boolean> {
    const { rowCount } = await this.pool.query('DELETE FROM stories WHERE id = $1', [id]);
    return (rowCount ?? 0) > 0;
  }
}
