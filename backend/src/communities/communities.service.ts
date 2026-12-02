/**
 * BlablaX — Communities & channels (Phase 5–8).
 *
 * A community is a named group of members that owns channels. A channel
 * is backed by a real conversation of type `channel` (created through
 * ConversationsService), so channel messages reuse the messages service,
 * membership/roles reuse conversation participants, and read receipts,
 * search and the offline queue all work unchanged.
 *
 * STORAGE NOTE: communities and channels have NO tables in
 * migrations/001_init.sql (see migrations/MIGRATION_NOTE_002.md for the
 * proposed DDL). Until that migration lands, community/channel records
 * live in this clearly-labelled in-memory store — lost on restart,
 * process-local. The underlying channel *conversations* and *messages*
 * are durable (Postgres when DATABASE_URL is set); only the
 * community/channel metadata is in-memory. Do not present community
 * records as durable until the migration lands.
 */
import { BadRequestException, ForbiddenException, Injectable, NotFoundException } from '@nestjs/common';
import { v4 as uuid } from 'uuid';
import { ConversationsService } from '../conversations/conversations.service';
import { MessagesService, Message } from '../messages/messages.service';
import { ConversationType } from '../conversations/dto';
import { MessageType } from '../messages/dto';

export interface CommunityMember { userId: string; role: 'owner' | 'admin' | 'member'; joinedAt: Date; }
export interface Community { id: string; name: string; description?: string; ownerId: string; members: CommunityMember[]; createdAt: Date; }
export interface Channel { id: string; communityId: string; name: string; topic?: string; conversationId: string; createdBy: string; createdAt: Date; }

export interface CommunityStore {
  createCommunity(c: Community): Promise<Community>;
  getCommunity(id: string): Promise<Community | undefined>;
  listCommunitiesForUser(userId: string): Promise<Community[]>;
  updateCommunity(c: Community): Promise<Community>;
  createChannel(ch: Channel): Promise<Channel>;
  getChannel(id: string): Promise<Channel | undefined>;
  listChannels(communityId: string): Promise<Channel[]>;
}

/** Development / test store. Data is lost on restart — see header. */
export class InMemoryCommunityStore implements CommunityStore {
  private readonly communities = new Map<string, Community>();
  private readonly channels = new Map<string, Channel>();

  async createCommunity(c: Community): Promise<Community> { this.communities.set(c.id, c); return c; }
  async getCommunity(id: string): Promise<Community | undefined> { return this.communities.get(id); }
  async listCommunitiesForUser(userId: string): Promise<Community[]> {
    return [...this.communities.values()].filter((c) => c.members.some((m) => m.userId === userId));
  }
  async updateCommunity(c: Community): Promise<Community> { this.communities.set(c.id, c); return c; }
  async createChannel(ch: Channel): Promise<Channel> { this.channels.set(ch.id, ch); return ch; }
  async getChannel(id: string): Promise<Channel | undefined> { return this.channels.get(id); }
  async listChannels(communityId: string): Promise<Channel[]> {
    return [...this.channels.values()].filter((ch) => ch.communityId === communityId);
  }
}

@Injectable()
export class CommunitiesService {
  /**
   * Field, not a constructor parameter (same pattern as AgentService's
   * store): there is no Postgres CommunityStore yet, so there is no DI
   * token to inject. Swap for the Pg store when MIGRATION_NOTE_002 lands.
   */
  private readonly store: CommunityStore = new InMemoryCommunityStore();

  constructor(private readonly convs: ConversationsService, private readonly msgs: MessagesService) {}

  async createCommunity(ownerId: string, name: string, description?: string): Promise<Community> {
    if (!name?.trim()) throw new BadRequestException('Community name is required.');
    const community: Community = {
      id: uuid(),
      name: name.trim(),
      description: description?.trim() || undefined,
      ownerId,
      members: [{ userId: ownerId, role: 'owner', joinedAt: new Date() }],
      createdAt: new Date(),
    };
    return this.store.createCommunity(community);
  }

  listCommunities(userId: string): Promise<Community[]> {
    return this.store.listCommunitiesForUser(userId);
  }

  async getCommunity(id: string, userId: string): Promise<Community> {
    const c = await this.requireCommunity(id);
    if (!c.members.some((m) => m.userId === userId)) throw new ForbiddenException('Not a member of this community');
    return c;
  }

  async addCommunityMember(communityId: string, adderId: string, userId: string, role: CommunityMember['role'] = 'member'): Promise<Community> {
    const c = await this.requireCommunity(communityId);
    const adder = c.members.find((m) => m.userId === adderId);
    if (!adder || (adder.role !== 'owner' && adder.role !== 'admin')) {
      throw new ForbiddenException('Only community owners/admins can add members');
    }
    if (role === 'owner') throw new ForbiddenException('Ownership cannot be transferred this way.');
    if (!c.members.some((m) => m.userId === userId)) {
      c.members.push({ userId, role, joinedAt: new Date() });
      // Community membership grants access to the community's existing
      // channels: add the user to each channel's backing conversation.
      const channels = await this.store.listChannels(communityId);
      for (const ch of channels) {
        await this.convs.addParticipant(ch.conversationId, userId, 'member');
      }
    }
    return this.store.updateCommunity(c);
  }

  /** Create a channel inside a community (caller must be a member). */
  async createChannel(communityId: string, creatorId: string, name: string, topic?: string): Promise<Channel> {
    const c = await this.requireCommunity(communityId);
    if (!c.members.some((m) => m.userId === creatorId)) throw new ForbiddenException('Not a member of this community');
    if (!name?.trim()) throw new BadRequestException('Channel name is required.');
    // The channel conversation starts with all current community members;
    // members who join the community later are added via addChannelMember.
    const memberIds = c.members.map((m) => m.userId);
    const conversation = await this.convs.create(creatorId, ConversationType.CHANNEL, memberIds.filter((id) => id !== creatorId), name.trim());
    const channel: Channel = {
      id: uuid(),
      communityId,
      name: name.trim(),
      topic: topic?.trim() || undefined,
      conversationId: conversation.id,
      createdBy: creatorId,
      createdAt: new Date(),
    };
    return this.store.createChannel(channel);
  }

  async listChannels(communityId: string, userId: string): Promise<Channel[]> {
    await this.getCommunity(communityId, userId);
    return this.store.listChannels(communityId);
  }

  async getChannel(channelId: string, userId: string): Promise<Channel> {
    const ch = await this.requireChannel(channelId);
    await this.getCommunity(ch.communityId, userId);
    return ch;
  }

  /** Channel membership/roles reuse conversation participants. */
  async addChannelMember(channelId: string, adderId: string, userId: string, role: 'admin' | 'member' = 'member'): Promise<Channel> {
    const ch = await this.requireChannel(channelId);
    const community = await this.getCommunity(ch.communityId, adderId);
    const adder = community.members.find((m) => m.userId === adderId);
    if (!adder || (adder.role !== 'owner' && adder.role !== 'admin')) {
      throw new ForbiddenException('Only community owners/admins can add channel members');
    }
    await this.convs.addParticipant(ch.conversationId, userId, role);
    return ch;
  }

  async listChannelMembers(channelId: string, userId: string) {
    const ch = await this.getChannel(channelId, userId);
    const conv = await this.convs.get(ch.conversationId);
    return conv.participants;
  }

  /** Post to a channel — reuses MessagesService (same send path as DMs/groups). */
  async postToChannel(channelId: string, senderId: string, type: MessageType, content?: string, mediaId?: string, replyToId?: string): Promise<Message> {
    const ch = await this.getChannel(channelId, senderId);
    const conv = await this.convs.get(ch.conversationId);
    if (!conv.participants.some((p) => p.userId === senderId)) throw new ForbiddenException('Not a member of this channel');
    return this.msgs.send(ch.conversationId, senderId, type, content, mediaId, replyToId, conv.participants.map((p) => p.userId));
  }

  async listChannelMessages(channelId: string, userId: string, limit = 50): Promise<Message[]> {
    const ch = await this.getChannel(channelId, userId);
    return this.msgs.list(ch.conversationId, limit);
  }

  private async requireCommunity(id: string): Promise<Community> {
    const c = await this.store.getCommunity(id);
    if (!c) throw new NotFoundException('Community not found');
    return c;
  }

  private async requireChannel(id: string): Promise<Channel> {
    const ch = await this.store.getChannel(id);
    if (!ch) throw new NotFoundException('Channel not found');
    return ch;
  }
}
