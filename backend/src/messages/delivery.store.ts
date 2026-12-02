/**
 * BlablaX — Message delivery / read receipts (Phase 5–8).
 *
 * `message_deliveries` concept: one row per (message, participant) with
 * a delivery status (`sent` → `delivered` → `read`) plus timestamps.
 *
 * HONEST STORAGE NOTE: there is NO `message_deliveries` table in
 * migrations/001_init.sql (see migrations/MIGRATION_NOTE_002.md for the
 * proposed DDL). Until that migration lands, deliveries live in this
 * clearly-labelled in-memory store — lost on restart, process-local,
 * and NOT durable. The per-message `readBy` array on the message row
 * itself (Postgres `messages.read_by` / in-memory) remains the durable
 * read signal; this store only adds the sent/delivered/read breakdown
 * per participant. Do not present in-memory delivery rows as durable.
 *
 * When the Postgres table lands, swap `InMemoryMessageDeliveryStore`
 * for a Pg implementation behind the same interface (same method
 * signatures, same `undefined`-for-missing semantics).
 */

export type DeliveryStatus = 'sent' | 'delivered' | 'read';

export interface MessageDelivery {
  messageId: string;
  userId: string;
  status: DeliveryStatus;
  sentAt: Date;
  deliveredAt?: Date;
  readAt?: Date;
}

export interface MessageDeliveryStore {
  /** Create one 'sent' row per recipient (idempotent per message+user). */
  recordSent(messageId: string, userIds: string[]): Promise<void>;
  markDelivered(messageId: string, userId: string): Promise<MessageDelivery | undefined>;
  markRead(messageId: string, userId: string): Promise<MessageDelivery | undefined>;
  listForMessage(messageId: string): Promise<MessageDelivery[]>;
}

/** Development / test store. Data is lost on restart — see header. */
export class InMemoryMessageDeliveryStore implements MessageDeliveryStore {
  private readonly rows = new Map<string, MessageDelivery>();

  private key(messageId: string, userId: string): string {
    return `${messageId}:${userId}`;
  }

  async recordSent(messageId: string, userIds: string[]): Promise<void> {
    for (const userId of userIds) {
      const key = this.key(messageId, userId);
      if (!this.rows.has(key)) {
        this.rows.set(key, { messageId, userId, status: 'sent', sentAt: new Date() });
      }
    }
  }

  async markDelivered(messageId: string, userId: string): Promise<MessageDelivery | undefined> {
    const row = this.rows.get(this.key(messageId, userId));
    if (!row) return undefined;
    if (row.status === 'sent') {
      row.status = 'delivered';
      row.deliveredAt = new Date();
    }
    return row;
  }

  async markRead(messageId: string, userId: string): Promise<MessageDelivery | undefined> {
    const row = this.rows.get(this.key(messageId, userId));
    if (!row) return undefined;
    row.status = 'read';
    row.deliveredAt = row.deliveredAt ?? new Date();
    row.readAt = new Date();
    return row;
  }

  async listForMessage(messageId: string): Promise<MessageDelivery[]> {
    return [...this.rows.values()]
      .filter((r) => r.messageId === messageId)
      .sort((a, b) => a.sentAt.getTime() - b.sentAt.getTime());
  }
}
