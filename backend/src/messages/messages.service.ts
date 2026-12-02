import { ForbiddenException, Inject, Injectable, NotFoundException, Optional } from '@nestjs/common';
import { MessageType } from './dto';
import { normalizeArabicText } from './arabic-normalize';
import { MESSAGE_REPOSITORY, MessageRepository, OFFLINE_QUEUE_STORE } from '../database/repositories';
import type { OfflineQueueStore } from '../database/offline-queue-store';
import { InMemoryMessageDeliveryStore, MessageDelivery, MessageDeliveryStore } from './delivery.store';
import { ConversationsService } from '../conversations/conversations.service';
import { MetricsService } from '../common/observability/metrics.service';
export interface Message { id: string; conversationId: string; senderId: string; type: MessageType; content?: string; mediaId?: string; replyToId?: string; createdAt: Date; editedAt?: Date; deletedAt?: Date; readBy: string[]; }
export interface QueuedMessage { message: Message; queuedAt: Date; reason: 'recipient_offline'; }
/**
 * MessagesService — business rules only. Message rows live in the injected
 * MessageRepository (Postgres `messages` when DATABASE_URL is set, otherwise
 * the clearly-labelled in-memory fallback). The offline queue lives in the
 * injected OfflineQueueStore (Redis when REDIS_URL is set — survives a
 * restart — otherwise in-memory only, lost on restart).
 *
 * Search is scoped to conversations the caller participates in: the
 * service resolves the caller's conversation ids and passes them to the
 * repository, which never searches outside that set. The query is
 * normalised first (see `messages/arabic-normalize.ts`: hamza/alef
 * unification, diacritics stripped) and results are ranked — exact
 * normalised matches first, then trigram-similar matches (Pg:
 * `ts_rank` + `similarity()` over `content_normalized`, migration 002;
 * in-memory: the same trigram Dice coefficient).
 *
 * Read receipts: the durable read signal is the message's `readBy`
 * array. The per-participant sent/delivered/read breakdown lives in
 * the delivery store — in-memory only until `message_deliveries` lands
 * in a migration (see delivery.store.ts / MIGRATION_NOTE_002.md).
 */
@Injectable()
export class MessagesService {
  /** Delivery store is a field, not a constructor parameter (same pattern
   * as AgentService's store): it has no Postgres implementation yet, so
   * there is no DI token to inject. Swap for a Pg store when the
   * `message_deliveries` migration lands. */
  private readonly deliveries: MessageDeliveryStore = new InMemoryMessageDeliveryStore();

  constructor(
    @Inject(MESSAGE_REPOSITORY) private readonly repo: MessageRepository,
    @Inject(OFFLINE_QUEUE_STORE) private readonly queue: OfflineQueueStore,
    @Optional() private readonly convs?: ConversationsService,
    @Optional() private readonly metrics?: MetricsService,
  ) {}
  async send(conversationId: string, senderId: string, type: MessageType, content?: string, mediaId?: string, replyToId?: string, participantIds?: string[]): Promise<Message> {
    const message = await this.repo.create({ conversationId, senderId, type, content, mediaId, replyToId });
    // Delivery rows for every other participant start as 'sent'.
    const recipients = (participantIds ?? []).filter((id) => id !== senderId);
    if (recipients.length > 0) await this.deliveries.recordSent(message.id, recipients);
    this.metrics?.recordMessageSent();
    return message;
  }
  list(conversationId: string, limit = 50): Promise<Message[]> {
    return this.repo.list(conversationId, limit);
  }
  /**
   * Search message content across ALL conversations the user
   * participates in. Returns [] for an empty query. The caller can
   * never see messages from conversations they are not in.
   */
  async search(userId: string, query: string, limit = 50): Promise<Message[]> {
    if (!this.convs) throw new Error('Message search requires ConversationsService (not wired).');
    if (!normalizeArabicText(query)) return [];
    const convs = await this.convs.listForUser(userId);
    return this.repo.search(query, convs.map((c) => c.id), limit);
  }
  async edit(id: string, senderId: string, content: string): Promise<Message> {
    const m = await this.require(id); if (m.senderId !== senderId) throw new ForbiddenException('Only the sender can edit');
    const updated = await this.repo.updateContent(id, content); if (!updated) throw new NotFoundException('Message not found'); return updated;
  }
  async delete(id: string, senderId: string): Promise<Message> {
    const m = await this.require(id); if (m.senderId !== senderId) throw new ForbiddenException('Only the sender can delete');
    const updated = await this.repo.softDelete(id); if (!updated) throw new NotFoundException('Message not found'); return updated;
  }
  async markRead(id: string, userId: string): Promise<Message> {
    const updated = await this.repo.addReader(id, userId); if (!updated) throw new NotFoundException('Message not found');
    await this.deliveries.markRead(id, userId);
    return updated;
  }
  /** Mark a message delivered to a participant (does not imply read). */
  async markDelivered(id: string, userId: string): Promise<MessageDelivery | undefined> {
    await this.require(id);
    return this.deliveries.markDelivered(id, userId);
  }
  /**
   * Per-participant delivery/read status for a message. The caller must
   * be a participant of the message's conversation; otherwise 403.
   * Returns the delivery rows plus the durable `readBy` list, so a
   * caller can always see who read the message even if the in-memory
   * delivery rows were lost on restart.
   */
  async getReceipts(id: string, requesterId: string): Promise<{ messageId: string; readBy: string[]; deliveries: MessageDelivery[] }> {
    const m = await this.require(id);
    if (this.convs && !(await this.convs.isParticipant(m.conversationId, requesterId))) {
      throw new ForbiddenException('Not a participant of this conversation');
    }
    return { messageId: m.id, readBy: m.readBy, deliveries: await this.deliveries.listForMessage(id) };
  }
  queueForOffline(recipientId: string, message: Message): Promise<void> { return this.queue.enqueue(recipientId, message); }
  drainOfflineQueue(recipientId: string): Promise<Message[]> { return this.queue.drain(recipientId); }
  queuedForOffline(recipientId: string): Promise<number> { return this.queue.size(recipientId); }
  private async require(id: string): Promise<Message> { const m = await this.repo.findById(id); if (!m) throw new NotFoundException('Message not found'); return m; }
}
