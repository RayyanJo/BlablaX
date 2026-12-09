/**
 * BlablaX — In-memory repository implementations (Phase 3–4 fallback).
 *
 * CLEARLY LABELLED FALLBACK: these are used ONLY when `DATABASE_URL` is
 * not set (see DatabaseModule). Data lives in process memory and is LOST
 * on restart. They implement the same interfaces as the Pg repositories
 * so services behave identically in both modes (same return shapes, same
 * `undefined`-for-missing semantics); only durability differs.
 *
 * Do NOT present data stored here as durable.
 */
import { v4 as uuid } from 'uuid';
import { normalizeArabicText, rankSearchResults } from '../messages/arabic-normalize';
import type { UserRecord, BlockRecord, ReportRecord, PrivacySettings, UserRole } from '../users/users.service';
import type { Conversation, Participant } from '../conversations/conversations.service';
import type { Message } from '../messages/messages.service';
import type { SessionRecord } from '../auth/auth.service';
import type { MediaAsset, Attachment, MediaType } from '../media/media.service';
import type { UserRepository, ConversationRepository, MessageRepository, MessageCursor, SessionRepository, MediaRepository, PushDeviceRepository, StoredPushDevice, StarredMessageRepository, StarredMessage, StoryRepository } from './repositories';
import type { MessageReaction } from '../messages/messages.service';
import type { Story } from '../stories/stories.service';

export class InMemoryUserRepository implements UserRepository {
  private readonly users = new Map<string, UserRecord>();
  private readonly blocks = new Map<string, BlockRecord>();
  private readonly reports: ReportRecord[] = [];

  async create(data: { email: string; displayName: string; passwordHash?: string | null; googleId?: string; provider?: string }): Promise<UserRecord> {
    const user: UserRecord = { id: uuid(), email: data.email, displayName: data.displayName, role: 'user', plan: 'free', passwordHash: data.passwordHash ?? null, privacy: { showLastSeen: true, allowAiInGroups: false, allowMessagesFromStrangers: true }, createdAt: new Date(), googleId: data.googleId, provider: data.provider ?? 'email' };
    this.users.set(user.id, user);
    return user;
  }
  async findByEmail(email: string): Promise<UserRecord | undefined> { return [...this.users.values()].find((u) => u.email === email); }
  async findByGoogleId(googleId: string): Promise<UserRecord | undefined> { return [...this.users.values()].find((u) => u.googleId === googleId); }
  async linkGoogleId(id: string, googleId: string): Promise<UserRecord | undefined> {
    const u = this.users.get(id); if (!u) return undefined; u.googleId = googleId; u.provider = 'google'; return u;
  }
  async findById(id: string): Promise<UserRecord | undefined> { return this.users.get(id); }
  async findByAvatarMediaId(mediaAssetId: string): Promise<UserRecord | undefined> {
    return [...this.users.values()].find((u) => u.avatarUrl === `media:${mediaAssetId}`);
  }
  async list(): Promise<UserRecord[]> { return [...this.users.values()]; }
  async search(query: string): Promise<UserRecord[]> {
    const q = query.trim().toLowerCase();
    if (!q) return [];
    return [...this.users.values()].filter((u) => u.email.toLowerCase().includes(q) || u.displayName.toLowerCase().includes(q));
  }
  async updateProfile(id: string, patch: Partial<Pick<UserRecord, 'displayName' | 'bio' | 'avatarUrl'>>): Promise<UserRecord | undefined> {
    const u = this.users.get(id); if (!u) return undefined; Object.assign(u, patch); return u;
  }
  async updatePrivacy(id: string, patch: Partial<PrivacySettings>): Promise<PrivacySettings | undefined> {
    const u = this.users.get(id); if (!u) return undefined; Object.assign(u.privacy, patch); return u.privacy;
  }
  async setRole(id: string, role: UserRole): Promise<UserRecord | undefined> {
    const u = this.users.get(id); if (!u) return undefined; u.role = role; return u;
  }
  async setBanned(id: string, banned: boolean): Promise<UserRecord | undefined> {
    const u = this.users.get(id); if (!u) return undefined; u.banned = banned; return u;
  }
  async setPlan(id: string, plan: string): Promise<UserRecord | undefined> {
    const u = this.users.get(id); if (!u) return undefined; u.plan = plan; return u;
  }
  async block(blockerId: string, targetUserId: string, reason?: string): Promise<BlockRecord> {
    const r: BlockRecord = { id: uuid(), blockerId, targetUserId, reason, createdAt: new Date() };
    this.blocks.set(r.id, r); return r;
  }
  async isBlocked(a: string, b: string): Promise<boolean> {
    return [...this.blocks.values()].some((x) => (x.blockerId === a && x.targetUserId === b) || (x.blockerId === b && x.targetUserId === a));
  }
  async listBlocked(blockerId: string): Promise<BlockRecord[]> {
    return [...this.blocks.values()]
      .filter((x) => x.blockerId === blockerId)
      .sort((a, b) => b.createdAt.getTime() - a.createdAt.getTime());
  }
  async unblock(blockerId: string, targetUserId: string): Promise<boolean> {
    let deleted = false;
    for (const [id, x] of [...this.blocks.entries()]) {
      if (x.blockerId === blockerId && x.targetUserId === targetUserId) {
        this.blocks.delete(id);
        deleted = true;
      }
    }
    return deleted;
  }
  async report(reporterId: string, targetUserId: string, reason: string): Promise<ReportRecord> {
    const r: ReportRecord = { id: uuid(), reporterId, targetUserId, reason, createdAt: new Date(), status: 'open' };
    this.reports.push(r); return r;
  }
  async listReports(): Promise<ReportRecord[]> { return [...this.reports]; }
  async resolveReport(id: string, status: 'reviewed' | 'actioned'): Promise<ReportRecord | undefined> {
    const r = this.reports.find((x) => x.id === id); if (!r) return undefined; r.status = status; return r;
  }
}

export class InMemoryConversationRepository implements ConversationRepository {
  private readonly convs = new Map<string, Conversation>();
  /** `${userId}\n${conversationId}` -> archivedAt */
  private readonly archives = new Map<string, Date>();
  /** `${userId}\n${conversationId}` -> last-read watermark (migration 012). */
  private readonly lastRead = new Map<string, Date>();

  async create(input: { createdBy: string; type: Conversation['type']; title?: string; participants: Participant[] }): Promise<Conversation> {
    const c: Conversation = { id: uuid(), type: input.type, title: input.title, participants: [...input.participants], createdBy: input.createdBy, createdAt: new Date(), disappearingSeconds: null };
    this.convs.set(c.id, c); return c;
  }
  async get(id: string): Promise<Conversation | undefined> { return this.convs.get(id); }
  async findDmByParticipants(userIdA: string, userIdB: string): Promise<Conversation | undefined> {
    return [...this.convs.values()].find(
      (c) => c.type === 'dm' && c.participants.length === 2 && c.participants.some((p) => p.userId === userIdA) && c.participants.some((p) => p.userId === userIdB),
    );
  }
  async listForUser(userId: string): Promise<Conversation[]> {
    return [...this.convs.values()].filter((c) => c.participants.some((p) => p.userId === userId));
  }
  async isParticipant(id: string, userId: string): Promise<boolean> {
    const c = this.convs.get(id); return !!c?.participants.some((p) => p.userId === userId);
  }
  async addParticipant(id: string, userId: string, role: Participant['role'] = 'member'): Promise<Conversation | undefined> {
    const c = this.convs.get(id); if (!c) return undefined;
    if (!c.participants.some((p) => p.userId === userId)) c.participants.push({ userId, role, joinedAt: new Date() });
    return c;
  }
  async removeParticipant(id: string, userId: string): Promise<Conversation | undefined> {
    const c = this.convs.get(id); if (!c) return undefined;
    c.participants = c.participants.filter((p) => p.userId !== userId);
    return c;
  }
  async setParticipantRole(id: string, userId: string, role: Participant['role']): Promise<Conversation | undefined> {
    const c = this.convs.get(id); if (!c) return undefined;
    const p = c.participants.find((x) => x.userId === userId);
    if (p) p.role = role;
    return c;
  }
  async setAvatar(id: string, avatarUrl: string): Promise<Conversation | undefined> {
    const c = this.convs.get(id); if (!c) return undefined; c.avatarUrl = avatarUrl; return c;
  }
  async findByAvatarMediaId(mediaAssetId: string): Promise<Conversation | undefined> {
    return [...this.convs.values()].find((c) => c.avatarUrl === `media:${mediaAssetId}`);
  }
  async setDisappearingSeconds(id: string, seconds: number | null): Promise<Conversation | undefined> {
    const c = this.convs.get(id); if (!c) return undefined; c.disappearingSeconds = seconds; return c;
  }
  async listDisappearingTimers(): Promise<Array<{ conversationId: string; seconds: number }>> {
    return [...this.convs.values()].filter((c) => c.disappearingSeconds).map((c) => ({ conversationId: c.id, seconds: c.disappearingSeconds as number }));
  }
  async setArchived(userId: string, conversationId: string, archived: boolean): Promise<void> {
    const key = `${userId}\n${conversationId}`;
    if (archived) this.archives.set(key, new Date());
    else this.archives.delete(key);
  }
  async isArchived(userId: string, conversationId: string): Promise<boolean> {
    return this.archives.has(`${userId}\n${conversationId}`);
  }
  async listArchivedForUser(userId: string): Promise<string[]> {
    return [...this.archives.entries()]
      .filter(([key]) => key.startsWith(`${userId}\n`))
      .sort((a, b) => b[1].getTime() - a[1].getTime())
      .map(([key]) => key.slice(userId.length + 1));
  }
  async clearArchivedForConversationExcept(conversationId: string, exceptUserId: string): Promise<void> {
    for (const key of [...this.archives.keys()]) {
      const [userId, convId] = key.split('\n');
      if (convId === conversationId && userId !== exceptUserId) this.archives.delete(key);
    }
  }
  async setMuted(conversationId: string, userId: string, muted: boolean): Promise<Conversation | undefined> {
    const c = this.convs.get(conversationId); if (!c) return undefined;
    const p = c.participants.find((x) => x.userId === userId);
    if (p) p.muted = muted;
    return c;
  }
  async deleteConversation(id: string): Promise<boolean> {
    const existed = this.convs.delete(id);
    for (const key of [...this.archives.keys()]) {
      if (key.endsWith(`\n${id}`)) this.archives.delete(key);
    }
    for (const key of [...this.lastRead.keys()]) {
      if (key.endsWith(`\n${id}`)) this.lastRead.delete(key);
    }
    return existed;
  }
  async setLastRead(conversationId: string, userId: string, at: Date): Promise<void> {
    // Only forward, never back (same GREATEST rule as Pg).
    const key = `${userId}\n${conversationId}`;
    const prev = this.lastRead.get(key);
    if (!prev || at.getTime() > prev.getTime()) this.lastRead.set(key, new Date(at));
  }
  async lastReadForUser(userId: string): Promise<Map<string, Date | null>> {
    const out = new Map<string, Date | null>();
    for (const c of this.convs.values()) {
      if (!c.participants.some((p) => p.userId === userId)) continue;
      out.set(c.id, this.lastRead.get(`${userId}\n${c.id}`) ?? null);
    }
    return out;
  }
}

export class InMemoryMessageRepository implements MessageRepository {
  private readonly messages = new Map<string, Message>();
  /**
   * Insertion sequence per message id (create order) — the createdAt
   * tiebreak. Rapid creates can share a millisecond, and insertion
   * order IS the chronological order within such a tie (the old
   * stable-sort behaviour the batch A tests rely on). Pg breaks ties by
   * id instead (no insertion-order column exists there); both are a
   * deterministic total order, so paging is gapless either way.
   */
  private readonly insertionSeq = new Map<string, number>();
  private nextSeq = 0;
  /** messageId -> ("userId\nemoji" -> {emoji, userId, createdAt}) */
  private readonly reactions = new Map<string, Map<string, { emoji: string; userId: string; createdAt: Date }>>();

  async create(input: { conversationId: string; senderId: string; type: Message['type']; content?: string; mediaId?: string; replyToId?: string; citations?: Array<{ messageId: string; content: string }> }): Promise<Message> {
    const m: Message = { id: uuid(), conversationId: input.conversationId, senderId: input.senderId, type: input.type, content: input.content, mediaId: input.mediaId, replyToId: input.replyToId, createdAt: new Date(), readBy: [input.senderId], isE2eeEncrypted: false, citations: input.citations?.length ? [...input.citations] : undefined };
    this.messages.set(m.id, m); this.insertionSeq.set(m.id, this.nextSeq++); return m;
  }
  async findById(id: string): Promise<Message | undefined> { return this.messages.get(id); }
  async findByMediaId(mediaAssetId: string): Promise<Message | undefined> {
    return [...this.messages.values()].find((m) => m.mediaId === mediaAssetId);
  }
  async list(conversationId: string, limit = 50, before?: MessageCursor): Promise<Message[]> {
    // Latest-first paging (fix #5): chronological order is (createdAt,
    // insertion order); the page is the LAST `limit` of it. With a
    // cursor, only rows strictly older than the anchor in that order
    // qualify — the anchor itself is resolved from the full map (so a
    // deleted anchor still pages correctly), and an anchor this repo
    // has never seen fails closed with an empty page (the service
    // already 404s unknown ids before calling here).
    if (before && !this.messages.has(before.id)) return [];
    const seqOf = (id: string): number => this.insertionSeq.get(id) ?? Number.MAX_SAFE_INTEGER;
    const anchorSeq = before ? seqOf(before.id) : Number.MAX_SAFE_INTEGER;
    const isOlder = (m: Message): boolean =>
      !before ||
      m.createdAt.getTime() < before.createdAt.getTime() ||
      (m.createdAt.getTime() === before.createdAt.getTime() && seqOf(m.id) < anchorSeq);
    return [...this.messages.values()]
      .filter((m) => m.conversationId === conversationId && !m.deletedAt && isOlder(m))
      .sort((a, b) => a.createdAt.getTime() - b.createdAt.getTime() || seqOf(a.id) - seqOf(b.id))
      .slice(-limit);
  }
  async latestForConversations(conversationIds: string[]): Promise<Map<string, Message>> {
    const wanted = new Set(conversationIds);
    const out = new Map<string, Message>();
    for (const m of this.messages.values()) {
      if (!wanted.has(m.conversationId) || m.deletedAt) continue;
      const cur = out.get(m.conversationId);
      // Newest wins; on an exact createdAt tie the later-inserted
      // message wins (>=), matching the Pg `created_at DESC` order.
      if (!cur || m.createdAt.getTime() >= cur.createdAt.getTime()) out.set(m.conversationId, m);
    }
    return out;
  }
  async countUnreadForUser(userId: string, conversationIds: string[], lastReadAt: Map<string, Date | null>): Promise<Map<string, number>> {
    const wanted = new Set(conversationIds);
    const out = new Map<string, number>();
    for (const m of this.messages.values()) {
      if (!wanted.has(m.conversationId) || m.deletedAt) continue;
      if (m.senderId === userId) continue; // own messages are never unread
      const watermark = lastReadAt.get(m.conversationId) ?? null;
      if (watermark && m.createdAt.getTime() <= watermark.getTime()) continue;
      out.set(m.conversationId, (out.get(m.conversationId) ?? 0) + 1);
    }
    return out;
  }
  async updateContent(id: string, content: string): Promise<Message | undefined> {
    const m = this.messages.get(id); if (!m) return undefined; m.content = content; m.editedAt = new Date(); return m;
  }
  async softDelete(id: string): Promise<Message | undefined> {
    const m = this.messages.get(id); if (!m) return undefined; m.deletedAt = new Date(); m.content = undefined; return m;
  }
  async addReader(id: string, userId: string): Promise<Message | undefined> {
    const m = this.messages.get(id); if (!m) return undefined; if (!m.readBy.includes(userId)) m.readBy.push(userId); return m;
  }
  async toggleReaction(messageId: string, userId: string, emoji: string): Promise<MessageReaction[]> {
    const byMessage = this.reactions.get(messageId) ?? new Map<string, { emoji: string; userId: string; createdAt: Date }>();
    const key = `${userId}\n${emoji}`;
    if (byMessage.has(key)) byMessage.delete(key);
    else byMessage.set(key, { emoji, userId, createdAt: new Date() });
    this.reactions.set(messageId, byMessage);
    return this.reactionsFor(messageId);
  }
  async reactionsFor(messageId: string): Promise<MessageReaction[]> {
    return this.groupReactions(this.reactions.get(messageId));
  }
  async reactionsForMany(messageIds: string[]): Promise<Map<string, MessageReaction[]>> {
    const out = new Map<string, MessageReaction[]>();
    for (const id of messageIds) out.set(id, this.groupReactions(this.reactions.get(id)));
    return out;
  }
  /** Group one message's reaction rows by emoji, oldest emoji-group first. */
  private groupReactions(rows?: Map<string, { emoji: string; userId: string; createdAt: Date }>): MessageReaction[] {
    if (!rows || rows.size === 0) return [];
    const groups = new Map<string, { userIds: string[]; firstAt: number }>();
    for (const r of rows.values()) {
      const g = groups.get(r.emoji) ?? { userIds: [], firstAt: Number.MAX_SAFE_INTEGER };
      g.userIds.push(r.userId);
      g.firstAt = Math.min(g.firstAt, r.createdAt.getTime());
      groups.set(r.emoji, g);
    }
    return [...groups.entries()]
      .sort((a, b) => a[1].firstAt - b[1].firstAt)
      .map(([emoji, g]) => ({ emoji, count: g.userIds.length, userIds: g.userIds }));
  }
  async deleteExpiredForConversation(conversationId: string, cutoff: Date, limit: number): Promise<number> {
    // Same silent soft-delete as a manual delete (deleted_at + content
    // NULL, no tombstone), oldest first, bounded batch.
    const expired = [...this.messages.values()]
      .filter((m) => m.conversationId === conversationId && !m.deletedAt && m.createdAt.getTime() <= cutoff.getTime())
      .sort((a, b) => a.createdAt.getTime() - b.createdAt.getTime())
      .slice(0, limit);
    for (const m of expired) { m.deletedAt = new Date(); m.content = undefined; }
    return expired.length;
  }
  async search(query: string, conversationIds: string[], limit = 50): Promise<Message[]> {
    const q = normalizeArabicText(query);
    if (!q || conversationIds.length === 0) return [];
    const allowed = new Set(conversationIds);
    // Newest first, then ranked: rankSearchResults is a stable sort, so
    // equal scores keep recency order.
    const candidates = [...this.messages.values()]
      .filter((m) => !m.deletedAt && allowed.has(m.conversationId))
      .sort((a, b) => b.createdAt.getTime() - a.createdAt.getTime());
    return rankSearchResults(candidates, (m) => m.content ?? '', q)
      .slice(0, limit)
      .map((h) => h.item);
  }
}

export class InMemorySessionRepository implements SessionRepository {
  private readonly sessions = new Map<string, SessionRecord>();

  async create(session: SessionRecord): Promise<SessionRecord> { this.sessions.set(session.id, { ...session }); return session; }
  async findById(id: string): Promise<SessionRecord | undefined> { return this.sessions.get(id); }
  async deleteById(id: string): Promise<boolean> { return this.sessions.delete(id); }
  async listByUser(userId: string): Promise<SessionRecord[]> {
    return [...this.sessions.values()].filter((s) => s.userId === userId);
  }
}

export class InMemoryMediaRepository implements MediaRepository {
  private readonly assets = new Map<string, MediaAsset>();
  private readonly attachments: Attachment[] = [];

  async create(input: { s3Key: string; ownerId: string; mimeType: string; fileName: string; fileSizeBytes: number; mediaType: MediaType }): Promise<MediaAsset> {
    const a: MediaAsset = { id: uuid(), s3Key: input.s3Key, ownerId: input.ownerId, mimeType: input.mimeType, fileName: input.fileName, fileSizeBytes: input.fileSizeBytes, mediaType: input.mediaType, isE2eeEncrypted: false, status: 'uploading', createdAt: new Date(), updatedAt: new Date() };
    this.assets.set(a.id, a); return a;
  }
  async findById(id: string): Promise<MediaAsset | undefined> { return this.assets.get(id); }
  async findByS3Key(s3Key: string): Promise<MediaAsset | undefined> { return [...this.assets.values()].find((a) => a.s3Key === s3Key); }
  async listByOwner(ownerId: string): Promise<MediaAsset[]> {
    return [...this.assets.values()].filter((a) => a.ownerId === ownerId && !a.deletedAt);
  }
  async markReady(id: string): Promise<MediaAsset | undefined> { return this.setStatus(id, 'ready'); }
  async markFailed(id: string): Promise<MediaAsset | undefined> { return this.setStatus(id, 'failed'); }
  async softDelete(id: string): Promise<MediaAsset | undefined> {
    const a = this.assets.get(id); if (!a) return undefined; a.status = 'deleted'; a.deletedAt = new Date(); a.updatedAt = new Date(); return a;
  }
  async attachToMessage(messageId: string, mediaAssetId: string, position = 0): Promise<Attachment> {
    const att: Attachment = { id: uuid(), messageId, mediaAssetId, position, createdAt: new Date() };
    this.attachments.push(att); return att;
  }
  async listAttachments(messageId: string): Promise<Attachment[]> {
    return this.attachments.filter((a) => a.messageId === messageId).sort((a, b) => a.position - b.position);
  }
  private setStatus(id: string, status: MediaAsset['status']): MediaAsset | undefined {
    const a = this.assets.get(id); if (!a) return undefined; a.status = status; a.updatedAt = new Date(); return a;
  }
}

export class InMemoryPushDeviceRepository implements PushDeviceRepository {
  private readonly devices = new Map<string, StoredPushDevice>(); // `${userId}\n${deviceId}`
  async upsert(device: StoredPushDevice): Promise<StoredPushDevice> {
    const copy = { ...device };
    this.devices.set(`${device.userId}\n${device.deviceId}`, copy);
    return { ...copy };
  }
  async listByUser(userId: string): Promise<StoredPushDevice[]> {
    return [...this.devices.values()].filter((d) => d.userId === userId).map((d) => ({ ...d }));
  }
  async delete(userId: string, deviceId: string): Promise<boolean> {
    return this.devices.delete(`${userId}\n${deviceId}`);
  }
}

/**
 * In-memory StarredMessageRepository. Holds a reference to the shared
 * message repository so listStarred can return the message row (and
 * filter out soft-deleted messages) exactly like the Pg join does.
 */
export class InMemoryStarredMessageRepository implements StarredMessageRepository {
  /** `${userId}\n${messageId}` -> { conversationId, starredAt, seq } */
  private readonly stars = new Map<string, { conversationId: string; starredAt: Date; seq: number }>();
  private seq = 0;

  constructor(private readonly messages: MessageRepository) {}

  async toggleStar(userId: string, messageId: string, conversationId: string): Promise<boolean> {
    const key = `${userId}\n${messageId}`;
    if (this.stars.has(key)) {
      this.stars.delete(key);
      return false;
    }
    this.stars.set(key, { conversationId, starredAt: new Date(), seq: ++this.seq });
    return true;
  }
  async isStarred(userId: string, messageId: string): Promise<boolean> {
    return this.stars.has(`${userId}\n${messageId}`);
  }
  async starredIdsFor(userId: string, messageIds: string[]): Promise<Map<string, boolean>> {
    const out = new Map<string, boolean>();
    for (const id of messageIds) if (this.stars.has(`${userId}\n${id}`)) out.set(id, true);
    return out;
  }
  async listStarred(userId: string, opts: { limit: number; offset: number; q?: string }): Promise<{ items: StarredMessage[]; total: number }> {
    const q = (opts.q ?? '').trim();
    const qLower = q.toLowerCase();
    const qNorm = normalizeArabicText(q);
    const mine = [...this.stars.entries()]
      .filter(([key]) => key.startsWith(`${userId}\n`))
      .map(([key, v]) => ({ messageId: key.slice(userId.length + 1), ...v }))
      // Newest starred first; seq breaks same-millisecond ties (later star wins).
      .sort((a, b) => b.starredAt.getTime() - a.starredAt.getTime() || b.seq - a.seq);
    const items: StarredMessage[] = [];
    for (const s of mine) {
      const message = await this.messages.findById(s.messageId);
      if (!message || message.deletedAt) continue; // silent-deleted: never listed
      if (q) {
        const content = message.content ?? '';
        const matches = content.toLowerCase().includes(qLower) || (qNorm !== '' && normalizeArabicText(content).includes(qNorm));
        if (!matches) continue;
      }
      items.push({ message, starredAt: s.starredAt });
    }
    const total = items.length;
    return { items: items.slice(opts.offset, opts.offset + opts.limit), total };
  }
  async removeStarsForMessage(messageId: string): Promise<void> {
    for (const key of [...this.stars.keys()]) {
      if (key.endsWith(`\n${messageId}`)) this.stars.delete(key);
    }
  }
}

/** In-memory StoryRepository (same semantics as Pg: expiry filtered at read time). */
export class InMemoryStoryRepository implements StoryRepository {
  private readonly stories = new Map<string, Story>();

  async create(input: { userId: string; mediaAssetId: string; mediaType: Story['mediaType']; caption?: string; expiresAt: Date }): Promise<Story> {
    const s: Story = { id: uuid(), userId: input.userId, mediaAssetId: input.mediaAssetId, mediaType: input.mediaType, caption: input.caption, createdAt: new Date(), expiresAt: input.expiresAt };
    this.stories.set(s.id, s);
    return s;
  }
  async findById(id: string): Promise<Story | undefined> { return this.stories.get(id); }
  async findByMediaAssetId(mediaAssetId: string): Promise<Story | undefined> {
    return [...this.stories.values()].find((s) => s.mediaAssetId === mediaAssetId);
  }
  async listUnexpired(now: Date): Promise<Story[]> {
    return [...this.stories.values()]
      .filter((s) => s.expiresAt.getTime() > now.getTime())
      .sort((a, b) => b.createdAt.getTime() - a.createdAt.getTime());
  }
  async listUnexpiredForUser(userId: string, now: Date): Promise<Story[]> {
    return (await this.listUnexpired(now)).filter((s) => s.userId === userId);
  }
  async delete(id: string): Promise<boolean> { return this.stories.delete(id); }
}
