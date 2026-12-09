import { BadRequestException, ForbiddenException, Inject, Injectable, NotFoundException, Optional } from '@nestjs/common';
import { ConversationType } from './dto';
import { CONVERSATION_REPOSITORY, ConversationRepository, MESSAGE_REPOSITORY, MessageRepository, USER_REPOSITORY, UserRepository } from '../database/repositories';
import type { Message } from '../messages/messages.service';
import { MediaService } from '../media/media.service';
export interface Participant { userId: string; role: 'owner' | 'admin' | 'member'; joinedAt: Date; /** Mute flag for this membership (migration 012). False/absent = unmuted. */ muted?: boolean; }
export interface Conversation { id: string; type: ConversationType; title?: string; participants: Participant[]; createdBy: string; createdAt: Date; disappearingSeconds?: number | null; /** Group picture: a plain https URL, or a `media:<assetId>` reference resolved to a fresh presigned GET URL at serialization time (same convention as user avatars). */ avatarUrl?: string; /** Latest non-deleted message, attached by listForUser only (null when the conversation has no surviving message). The app parses it with Message.fromJson for the list tile preview. */ lastMessage?: Message | null; /** Last-activity time: the last message's createdAt, else createdAt. The app's tile time reads this (updatedAt), falling back to createdAt. */ updatedAt?: Date; /** The CALLER's mute state for this conversation (from their own membership row). Attached by listForUser / listArchived / get-with-viewer. */ muted?: boolean; /** Unread messages for the CALLER: non-deleted messages from OTHER senders created after the caller's last-read watermark (all of them when never read). Attached by listForUser / listArchived / get-with-viewer; 0 when everything is read. */ unreadCount?: number; }
/** Allowed disappearing-message timers: null = off, else 1 day / 7 days / 90 days. */
export const ALLOWED_DISAPPEARING_SECONDS: ReadonlyArray<number> = [86400, 604800, 7776000];
/** Canonical UUID shape (v1–v5). Pg throws a 500 on a non-UUID id sent to a uuid column, so ids from the URL are validated against this first and 404 instead. */
const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
/**
 * ConversationsService — business rules only; persistence lives in the
 * injected ConversationRepository (Postgres when DATABASE_URL is set,
 * otherwise the clearly-labelled in-memory fallback — see src/database/).
 */
@Injectable()
export class ConversationsService {
  constructor(
    @Inject(CONVERSATION_REPOSITORY) private readonly repo: ConversationRepository,
    @Inject(MESSAGE_REPOSITORY) private readonly messages: MessageRepository,
    // Optional only so existing manual constructions (other services'
    // tests) keep working — the real module always provides it via
    // DatabaseModule, and getOrCreateDm refuses without it.
    @Optional() @Inject(USER_REPOSITORY) private readonly users?: UserRepository,
    // Optional so older manual constructions keep working: avatar
    // resolution + group-picture setting need MediaService; without it
    // a `media:` avatar reference is omitted, never leaked raw.
    @Optional() private readonly media?: MediaService,
  ) {}
  /**
   * Load a conversation or 404. A non-UUID id 404s here instead of
   * letting Pg throw a 500 on the uuid column. Shared by every
   * participant-gated method below (get / add / leave / remove / role).
   */
  private async requireConversation(id: string): Promise<Conversation> {
    if (!UUID_RE.test(id)) throw new NotFoundException('Conversation not found');
    const c = await this.repo.get(id);
    if (!c) throw new NotFoundException('Conversation not found');
    return c;
  }
  /**
   * Create a conversation. When the users repo is wired (the real
   * module always wires it), a block in either direction between the
   * creator and any participant 403s — a blocked user must not be
   * pulled into a conversation with the person who blocked them (or
   * whom they blocked). Without the repo the check is skipped, so
   * older manual constructions keep working.
   */
  async create(createdBy: string, type: ConversationType, participantIds: string[], title?: string): Promise<Conversation> {
    const ids = Array.from(new Set([createdBy, ...participantIds]));
    if (this.users) {
      for (const other of ids) {
        if (other === createdBy) continue;
        if (await this.users.isBlocked(createdBy, other)) throw new ForbiddenException('Cannot create a conversation with a blocked user');
      }
    }
    const participants: Participant[] = ids.map((userId, i) => ({ userId, role: i === 0 ? 'owner' : 'member', joinedAt: new Date() }));
    return this.repo.create({ createdBy, type, title, participants });
  }
  /**
   * Create-or-get a 1:1 DM (QR add-friend flow). IDEMPOTENT: when a DM
   * already exists between the caller and the other user it is returned
   * with created=false; otherwise a new type-'dm' conversation with
   * exactly those two participants is created (created=true). 400 for a
   * self-DM or an empty userId; 404 when either user does not exist. A
   * group containing the same two users is never returned — only a
   * type-'dm' conversation with exactly those two participants counts.
   */
  async getOrCreateDm(callerId: string, otherUserId: string): Promise<{ conversation: Conversation; created: boolean }> {
    if (!otherUserId || typeof otherUserId !== 'string' || otherUserId.trim() === '') throw new BadRequestException('userId is required');
    if (otherUserId === callerId) throw new BadRequestException('Cannot create a DM with yourself');
    if (!this.users) throw new Error('getOrCreateDm requires a UserRepository');
    const [caller, other] = await Promise.all([this.users.findById(callerId), this.users.findById(otherUserId)]);
    if (!caller || !other) throw new NotFoundException('User not found');
    // A block in either direction bars the DM — including returning an
    // EXISTING one, so a block also cuts off a conversation created
    // before the block. isBlocked is symmetric (checks both directions).
    if (await this.users.isBlocked(callerId, otherUserId)) throw new ForbiddenException('Cannot create a DM with a blocked user');
    const existing = await this.repo.findDmByParticipants(callerId, otherUserId);
    if (existing) return { conversation: existing, created: false };
    const conversation = await this.create(callerId, ConversationType.DM, [otherUserId]);
    return { conversation, created: true };
  }
  /**
   * One conversation by id. Without a viewer the behaviour is
   * unchanged (internal callers: messages, communities, disappearing
   * timer). WITH a viewer, a non-participant gets 403 — a conversation
   * must never be readable by a stranger. A non-UUID id 404s (Pg
   * throws a 500 on a malformed uuid, see UUID_RE).
   */
  async get(id: string, viewerId?: string): Promise<Conversation> {
    const c = await this.requireConversation(id);
    if (viewerId !== undefined && !c.participants.some((p) => p.userId === viewerId)) throw new ForbiddenException('Not a participant');
    const resolved = await this.resolveAvatar(c);
    if (viewerId === undefined) return resolved;
    const [withState] = await this.attachReadState([resolved], viewerId);
    return withState;
  }
  /**
   * Set the group picture from a ready media asset the caller owns.
   * The conversation has roles (owner/admin/member), so only the
   * owner or an admin may change it — members get 403. Non-participants
   * also get 403 (never leak whether the conversation exists beyond
   * the 404 for a genuinely missing id). The picture is stored as the
   * `media:<assetId>` reference and resolved at serialization time.
   */
  async setAvatar(conversationId: string, userId: string, mediaId: string): Promise<Conversation> {
    const c = await this.requireConversation(conversationId);
    const me = c.participants.find((p) => p.userId === userId);
    if (!me) throw new ForbiddenException('Not a participant');
    if (me.role !== 'owner' && me.role !== 'admin') throw new ForbiddenException('Only the owner or an admin can change the group picture');
    if (!this.media) throw new Error('Setting a media group picture requires MediaService (not wired).');
    await this.media.requireReadyOwnedAsset(mediaId, userId);
    const updated = await this.repo.setAvatar(conversationId, MediaService.avatarRefFor(mediaId));
    if (!updated) throw new NotFoundException('Conversation not found');
    return this.resolveAvatar(updated);
  }
  /** Resolve one conversation's stored avatar value (plain URL passes through; media ref -> fresh presigned URL or undefined). */
  private async resolveAvatar(c: Conversation): Promise<Conversation> {
    if (c.avatarUrl === undefined) return c;
    if (!MediaService.isAvatarMediaRef(c.avatarUrl)) return c;
    const resolved = await this.media?.resolveAvatarUrl(c.avatarUrl);
    if (resolved === undefined) { const { avatarUrl: _a, ...rest } = c; return rest; }
    return { ...c, avatarUrl: resolved };
  }
  /** Resolve avatars for many conversations (list paths). */
  private async resolveAvatars(convs: Conversation[]): Promise<Conversation[]> {
    const out: Conversation[] = [];
    for (const c of convs) out.push(await this.resolveAvatar(c));
    return out;
  }
  /**
   * Every NON-archived conversation the user participates in, each with
   * its latest NON-deleted message attached as `lastMessage` (null when
   * the conversation has no surviving message) and `updatedAt` set to
   * that message's time (else the creation time). One batched lookup for
   * all conversations — never one query per conversation. Archived
   * conversations are excluded here; see listArchived.
   */
  async listForUser(userId: string): Promise<Conversation[]> {
    const convs = await this.repo.listForUser(userId);
    if (convs.length === 0) return convs;
    const archived = new Set(await this.repo.listArchivedForUser(userId));
    const visible = convs.filter((c) => !archived.has(c.id));
    return this.attachReadState(await this.resolveAvatars(await this.attachLatest(visible)), userId);
  }
  /**
   * The user's ARCHIVED conversations, with the same lastMessage /
   * updatedAt enrichment as listForUser. Most recently archived first.
   */
  async listArchived(userId: string): Promise<Conversation[]> {
    const convs = await this.repo.listForUser(userId);
    if (convs.length === 0) return convs;
    const archived = await this.repo.listArchivedForUser(userId);
    const order = new Map(archived.map((id, i) => [id, i]));
    const mine = convs.filter((c) => order.has(c.id)).sort((a, b) => (order.get(a.id) as number) - (order.get(b.id) as number));
    return this.attachReadState(await this.resolveAvatars(await this.attachLatest(mine)), userId);
  }
  /** Attach lastMessage + updatedAt to each conversation (one batched lookup). */
  private async attachLatest(convs: Conversation[]): Promise<Conversation[]> {
    if (convs.length === 0) return convs;
    const latest = await this.messages.latestForConversations(convs.map((c) => c.id));
    return convs.map((c) => {
      const last = latest.get(c.id);
      return { ...c, lastMessage: last ?? null, updatedAt: last?.createdAt ?? c.createdAt };
    });
  }
  /**
   * Attach the CALLER's per-conversation read state: `muted` (their
   * own membership flag) and `unreadCount` (non-deleted messages from
   * other senders after their last-read watermark). Two batched
   * lookups for the whole list — never one query per conversation.
   */
  private async attachReadState(convs: Conversation[], userId: string): Promise<Conversation[]> {
    if (convs.length === 0) return convs;
    const lastRead = await this.repo.lastReadForUser(userId);
    const unread = await this.messages.countUnreadForUser(userId, convs.map((c) => c.id), lastRead);
    return convs.map((c) => ({
      ...c,
      muted: c.participants.find((p) => p.userId === userId)?.muted ?? false,
      unreadCount: unread.get(c.id) ?? 0,
    }));
  }
  /**
   * Mute / unmute a conversation for the caller only (PATCH
   * /conversations/:id/mute). 404 unknown conversation, 403
   * non-member. Muting only silences notifications for the caller —
   * it never hides the conversation or stops messages arriving.
   * Returns `{conversationId, muted}`.
   */
  async setMuted(conversationId: string, userId: string, muted: boolean): Promise<{ conversationId: string; muted: boolean }> {
    const c = await this.requireConversation(conversationId);
    if (!c.participants.some((p) => p.userId === userId)) throw new ForbiddenException('Not a participant');
    const updated = await this.repo.setMuted(conversationId, userId, muted);
    if (!updated) throw new NotFoundException('Conversation not found');
    return { conversationId, muted };
  }
  /**
   * Mark a conversation read for the caller (POST
   * /conversations/:id/read): the watermark advances to the newest
   * surviving message (or now, when the conversation is empty), so
   * `unreadCount` becomes 0. 404 unknown, 403 non-member.
   */
  async markRead(conversationId: string, userId: string): Promise<{ conversationId: string; unreadCount: number }> {
    const c = await this.requireConversation(conversationId);
    if (!c.participants.some((p) => p.userId === userId)) throw new ForbiddenException('Not a participant');
    const latest = await this.messages.latestForConversations([conversationId]);
    await this.repo.setLastRead(conversationId, userId, latest.get(conversationId)?.createdAt ?? new Date());
    return { conversationId, unreadCount: 0 };
  }
  /**
   * Best-effort watermark advance for a message-list fetch: the
   * watermark moves to the newest message the caller just received
   * (never backwards — setLastRead takes the GREATEST). Never throws:
   * a read-marker failure must never fail message history. A stale
   * (paged-back) fetch cannot regress the watermark.
   */
  async markReadUpTo(conversationId: string, userId: string, at: Date): Promise<void> {
    try {
      if (!(await this.repo.isParticipant(conversationId, userId))) return;
      await this.repo.setLastRead(conversationId, userId, at);
    } catch {
      // Best-effort only (see markRead callers).
    }
  }
  /**
   * Hard-delete a conversation (DELETE /conversations/:id).
   *
   * Semantics (documented contract):
   * - DM: EITHER participant may delete it. The conversation row,
   *   ALL its messages and ALL memberships are hard-deleted — the
   *   conversation disappears from BOTH users' lists and cannot be
   *   undone. A new DM between the same pair can be created later
   *   (getOrCreateDm) and starts empty.
   * - Group / channel: ONLY the owner may delete it (a member gets
   *   403 and must use leave instead). Same hard delete for everyone:
   *   row + messages + memberships are gone for all participants.
   * - 404 unknown conversation, 403 non-participant (or non-owner
   *   for a group). Returns `{deleted: true, conversationId}`.
   */
  async deleteConversation(id: string, userId: string): Promise<{ deleted: boolean; conversationId: string }> {
    const c = await this.requireConversation(id);
    const me = c.participants.find((p) => p.userId === userId);
    if (!me) throw new ForbiddenException('Not a participant');
    if (c.type !== ConversationType.DM && me.role !== 'owner') {
      throw new ForbiddenException('Only the owner can delete a group');
    }
    const deleted = await this.repo.deleteConversation(id);
    if (!deleted) throw new NotFoundException('Conversation not found');
    return { deleted: true, conversationId: id };
  }
  /**
   * Archive / unarchive a conversation for ONE user only (per-user row
   * in conversation_archives — never a column on the shared
   * conversation). Any participant may archive for themselves.
   * 404 when the conversation does not exist, 403 when the caller is
   * not a participant.
   */
  async setArchived(conversationId: string, userId: string, archived: boolean): Promise<{ conversationId: string; archived: boolean }> {
    const c = await this.requireConversation(conversationId);
    if (!c.participants.some((p) => p.userId === userId)) throw new ForbiddenException('Not a participant');
    await this.repo.setArchived(userId, conversationId, archived);
    return { conversationId, archived };
  }
  /**
   * Auto-unarchive hook (called by MessagesService.send): a new message
   * brings the conversation back for every recipient, but NOT for the
   * sender (their own archive stays until they unarchive it).
   */
  clearArchivedForConversationExcept(conversationId: string, exceptUserId: string): Promise<void> {
    return this.repo.clearArchivedForConversationExcept(conversationId, exceptUserId);
  }
  /**
   * Membership check. A malformed (non-UUID) conversation id can never
   * be a conversation — return false here instead of letting Pg throw
   * a 500 on the uuid column (reliability round, item 8c). Every caller
   * treats false as "not a participant" (403); routes that must 404 on
   * a bad id resolve the conversation first (see MessagesController).
   */
  isParticipant(id: string, userId: string): Promise<boolean> {
    if (!UUID_RE.test(id)) return Promise.resolve(false);
    return this.repo.isParticipant(id, userId);
  }
  /**
   * Add a participant — HTTP path (caller-checked). 404 missing
   * conversation; 403 caller not a participant; 403 caller neither
   * owner nor admin; 403 only the owner may grant 'admin'; 400 invalid
   * role; 404 unknown target user (when the users repo is wired); 403
   * a block between the target and the caller or any current
   * participant (when the users repo is wired).
   */
  async addParticipant(callerId: string, id: string, userId: string, role: Participant['role']): Promise<Conversation>;
  /**
   * Add a participant — INTERNAL path (3 args), kept for
   * CommunitiesService.addCommunityMember / addChannelMember: those
   * already authorized the adder as a community owner/admin, and
   * community membership itself grants channel access, so no caller
   * checks run here. Same persistence as before (no-op when the user
   * is already a participant). The 4-arg form above is the only one
   * the HTTP controller uses.
   */
  async addParticipant(id: string, userId: string, role?: Participant['role']): Promise<Conversation>;
  async addParticipant(...args: unknown[]): Promise<Conversation> {
    if (args.length >= 4) {
      const [callerId, id, userId, role] = args as [string, string, string, Participant['role']];
      return this.addParticipantChecked(callerId, id, userId, role);
    }
    const [id, userId, role = 'member'] = args as [string, string, Participant['role']?];
    const c = await this.repo.addParticipant(id, userId, role);
    if (!c) throw new NotFoundException('Conversation not found');
    return c;
  }
  private async addParticipantChecked(callerId: string, id: string, userId: string, role: Participant['role']): Promise<Conversation> {
    const c = await this.requireConversation(id);
    const caller = c.participants.find((p) => p.userId === callerId);
    if (!caller) throw new ForbiddenException('Not a participant');
    if (caller.role !== 'owner' && caller.role !== 'admin') throw new ForbiddenException('Only the owner or an admin can add participants');
    if (role === 'admin' && caller.role !== 'owner') throw new ForbiddenException('Only the owner can add an admin');
    if (role !== 'member' && role !== 'admin') throw new BadRequestException("role must be 'member' or 'admin'");
    if (this.users) {
      if (!(await this.users.findById(userId))) throw new NotFoundException('User not found');
      if (await this.users.isBlocked(callerId, userId)) throw new ForbiddenException('Cannot add a blocked user');
      for (const p of c.participants) {
        if (p.userId !== callerId && (await this.users.isBlocked(p.userId, userId))) throw new ForbiddenException('Cannot add a user blocked by a participant');
      }
    }
    const updated = await this.repo.addParticipant(id, userId, role);
    if (!updated) throw new NotFoundException('Conversation not found');
    return updated;
  }
  /**
   * Leave a conversation (DELETE /participants/me). 404 missing, 403
   * non-participant. When the OWNER leaves and others remain,
   * ownership passes to the earliest-joined remaining ADMIN, else the
   * earliest-joined remaining member; when the owner was the last
   * participant the conversation is simply left empty.
   */
  async leaveConversation(id: string, userId: string): Promise<Conversation> {
    const c = await this.requireConversation(id);
    const me = c.participants.find((p) => p.userId === userId);
    if (!me) throw new ForbiddenException('Not a participant');
    const updated = await this.repo.removeParticipant(id, userId);
    if (!updated) throw new NotFoundException('Conversation not found');
    if (me.role === 'owner' && updated.participants.length > 0) {
      const rank = (r: Participant['role']) => (r === 'admin' ? 0 : 1);
      const next = [...updated.participants].sort((a, b) => rank(a.role) - rank(b.role) || a.joinedAt.getTime() - b.joinedAt.getTime())[0];
      const withOwner = await this.repo.setParticipantRole(id, next.userId, 'owner');
      return withOwner ?? updated;
    }
    return updated;
  }
  /**
   * Remove a participant (owner only). 404 missing conversation, 403
   * caller not a participant / not the owner, 403 the target IS the
   * owner (ownership moves only by the owner leaving), 404 the target
   * is not a participant.
   */
  async removeParticipant(callerId: string, id: string, userId: string): Promise<Conversation> {
    const c = await this.requireConversation(id);
    const caller = c.participants.find((p) => p.userId === callerId);
    if (!caller) throw new ForbiddenException('Not a participant');
    if (caller.role !== 'owner') throw new ForbiddenException('Only the owner can remove participants');
    const target = c.participants.find((p) => p.userId === userId);
    if (!target) throw new NotFoundException('Participant not found');
    if (target.role === 'owner') throw new ForbiddenException('Cannot remove the owner');
    const updated = await this.repo.removeParticipant(id, userId);
    if (!updated) throw new NotFoundException('Conversation not found');
    return updated;
  }
  /**
   * Change a participant's role (owner only, 'member' | 'admin'). 404
   * missing conversation / target not a participant, 403 caller not
   * the owner, 403 the target IS the owner, 400 invalid role
   * ('owner' is not grantable here — ownership moves only by leaving).
   */
  async setParticipantRole(callerId: string, id: string, userId: string, role: Participant['role']): Promise<Conversation> {
    const c = await this.requireConversation(id);
    const caller = c.participants.find((p) => p.userId === callerId);
    if (!caller) throw new ForbiddenException('Not a participant');
    if (caller.role !== 'owner') throw new ForbiddenException('Only the owner can change participant roles');
    const target = c.participants.find((p) => p.userId === userId);
    if (!target) throw new NotFoundException('Participant not found');
    if (target.role === 'owner') throw new ForbiddenException('Cannot change the owner’s role');
    if (role !== 'member' && role !== 'admin') throw new BadRequestException("role must be 'member' or 'admin'");
    const updated = await this.repo.setParticipantRole(id, userId, role);
    if (!updated) throw new NotFoundException('Conversation not found');
    return updated;
  }
  /**
   * Set the disappearing-message timer for a conversation (null = off).
   * Any participant may set it (no admin-only rule). The value must be
   * null or one of ALLOWED_DISAPPEARING_SECONDS, otherwise 400.
   */
  async setDisappearing(id: string, seconds: number | null): Promise<Conversation> {
    if (seconds !== null && (typeof seconds !== 'number' || !ALLOWED_DISAPPEARING_SECONDS.includes(seconds))) {
      throw new BadRequestException('seconds must be null, 86400, 604800 or 7776000');
    }
    await this.get(id);
    const c = await this.repo.setDisappearingSeconds(id, seconds); if (!c) throw new NotFoundException('Conversation not found'); return c;
  }
  /** All conversations with a timer switched on (for the expiry sweeper). */
  listDisappearingTimers(): Promise<Array<{ conversationId: string; seconds: number }>> {
    return this.repo.listDisappearingTimers();
  }
}
