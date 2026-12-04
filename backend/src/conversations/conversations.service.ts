import { BadRequestException, ForbiddenException, Inject, Injectable, NotFoundException, Optional } from '@nestjs/common';
import { ConversationType } from './dto';
import { CONVERSATION_REPOSITORY, ConversationRepository, MESSAGE_REPOSITORY, MessageRepository, USER_REPOSITORY, UserRepository } from '../database/repositories';
import type { Message } from '../messages/messages.service';
import { MediaService } from '../media/media.service';
export interface Participant { userId: string; role: 'owner' | 'admin' | 'member'; joinedAt: Date; }
export interface Conversation { id: string; type: ConversationType; title?: string; participants: Participant[]; createdBy: string; createdAt: Date; disappearingSeconds?: number | null; /** Group picture: a plain https URL, or a `media:<assetId>` reference resolved to a fresh presigned GET URL at serialization time (same convention as user avatars). */ avatarUrl?: string; /** Latest non-deleted message, attached by listForUser only (null when the conversation has no surviving message). The app parses it with Message.fromJson for the list tile preview. */ lastMessage?: Message | null; /** Last-activity time: the last message's createdAt, else createdAt. The app's tile time reads this (updatedAt), falling back to createdAt. */ updatedAt?: Date; }
/** Allowed disappearing-message timers: null = off, else 1 day / 7 days / 90 days. */
export const ALLOWED_DISAPPEARING_SECONDS: ReadonlyArray<number> = [86400, 604800, 7776000];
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
  create(createdBy: string, type: ConversationType, participantIds: string[], title?: string): Promise<Conversation> {
    const ids = Array.from(new Set([createdBy, ...participantIds]));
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
    const existing = await this.repo.findDmByParticipants(callerId, otherUserId);
    if (existing) return { conversation: existing, created: false };
    const conversation = await this.create(callerId, ConversationType.DM, [otherUserId]);
    return { conversation, created: true };
  }
  async get(id: string): Promise<Conversation> { const c = await this.repo.get(id); if (!c) throw new NotFoundException('Conversation not found'); return this.resolveAvatar(c); }
  /**
   * Set the group picture from a ready media asset the caller owns.
   * The conversation has roles (owner/admin/member), so only the
   * owner or an admin may change it — members get 403. Non-participants
   * also get 403 (never leak whether the conversation exists beyond
   * the 404 for a genuinely missing id). The picture is stored as the
   * `media:<assetId>` reference and resolved at serialization time.
   */
  async setAvatar(conversationId: string, userId: string, mediaId: string): Promise<Conversation> {
    const c = await this.repo.get(conversationId);
    if (!c) throw new NotFoundException('Conversation not found');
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
    return this.resolveAvatars(await this.attachLatest(visible));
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
    return this.resolveAvatars(await this.attachLatest(mine));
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
   * Archive / unarchive a conversation for ONE user only (per-user row
   * in conversation_archives — never a column on the shared
   * conversation). Any participant may archive for themselves.
   * 404 when the conversation does not exist, 403 when the caller is
   * not a participant.
   */
  async setArchived(conversationId: string, userId: string, archived: boolean): Promise<{ conversationId: string; archived: boolean }> {
    const c = await this.repo.get(conversationId);
    if (!c) throw new NotFoundException('Conversation not found');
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
  isParticipant(id: string, userId: string): Promise<boolean> { return this.repo.isParticipant(id, userId); }
  async addParticipant(id: string, userId: string, role: Participant['role'] = 'member'): Promise<Conversation> {
    const c = await this.repo.addParticipant(id, userId, role); if (!c) throw new NotFoundException('Conversation not found'); return c;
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
