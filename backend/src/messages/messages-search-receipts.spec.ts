/**
 * Message search + read receipts spec (Phase 5–8).
 *
 * Search is scoped to conversations the caller participates in — a user
 * can never find messages from a conversation they are not in.
 * Receipts track sent → delivered → read per participant (in-memory
 * delivery store; see delivery.store.ts — no message_deliveries table
 * exists in 001 yet). The durable read signal remains `readBy`.
 */
import { MessagesService } from './messages.service';
import { ConversationsService } from '../conversations/conversations.service';
import { InMemoryConversationRepository, InMemoryMessageRepository } from '../database/in-memory-repositories';
import { InMemoryOfflineQueueStore } from '../database/offline-queue-store';
import { ConversationType } from '../conversations/dto';
import { MessageType } from '../messages/dto';

describe('MessagesService search + receipts', () => {
  let msgs: MessagesService;
  let convs: ConversationsService;
  let convA: string;
  let convB: string;

  beforeEach(async () => {
    convs = new ConversationsService(new InMemoryConversationRepository(), new InMemoryMessageRepository());
    msgs = new MessagesService(new InMemoryMessageRepository(), new InMemoryOfflineQueueStore(), convs);
    // convA: u1 + u2. convB: u1 + u3. Both contain the word "pineapple".
    convA = (await convs.create('u1', ConversationType.GROUP, ['u2'], 'A')).id;
    convB = (await convs.create('u1', ConversationType.GROUP, ['u3'], 'B')).id;
    await msgs.send(convA, 'u1', MessageType.TEXT, 'I love pineapple pizza');
    await msgs.send(convB, 'u1', MessageType.TEXT, 'pineapple on pizza is a crime');
    await msgs.send(convA, 'u2', MessageType.TEXT, 'unrelated message here');
  });

  it('searches only conversations the caller participates in', async () => {
    const asU2 = await msgs.search('u2', 'pineapple');
    expect(asU2).toHaveLength(1);
    expect(asU2[0].conversationId).toBe(convA);

    const asU3 = await msgs.search('u3', 'pineapple');
    expect(asU3).toHaveLength(1);
    expect(asU3[0].conversationId).toBe(convB);

    // u1 is in both conversations.
    expect(await msgs.search('u1', 'pineapple')).toHaveLength(2);
    // u9 is in neither.
    expect(await msgs.search('u9', 'pineapple')).toHaveLength(0);
    // Case-insensitive; empty query finds nothing.
    expect(await msgs.search('u1', 'PINEAPPLE')).toHaveLength(2);
    expect(await msgs.search('u1', '   ')).toHaveLength(0);
    expect(await msgs.search('u1', 'no-such-word')).toHaveLength(0);
  });

  it('tracks sent → delivered → read per participant', async () => {
    const conv = await convs.get(convA);
    const m = await msgs.send(convA, 'u1', MessageType.TEXT, 'receipt test', undefined, undefined, conv.participants.map((p) => p.userId));

    // Right after send, u2 is 'sent'; the sender has no delivery row.
    let receipts = await msgs.getReceipts(m.id, 'u1');
    expect(receipts.readBy).toContain('u1');
    expect(receipts.deliveries.map((d) => d.userId)).toEqual(['u2']);
    expect(receipts.deliveries[0].status).toBe('sent');

    await msgs.markDelivered(m.id, 'u2');
    receipts = await msgs.getReceipts(m.id, 'u1');
    expect(receipts.deliveries[0].status).toBe('delivered');

    await msgs.markRead(m.id, 'u2');
    receipts = await msgs.getReceipts(m.id, 'u2');
    expect(receipts.deliveries[0].status).toBe('read');
    expect(receipts.deliveries[0].readAt).toBeTruthy();
    expect(receipts.readBy).toContain('u2'); // durable read signal

    // A non-participant cannot read receipts.
    await expect(msgs.getReceipts(m.id, 'u9')).rejects.toThrow(/Not a participant/);
    await expect(msgs.getReceipts('no-such-message', 'u1')).rejects.toThrow(/not found/i);
  });
});
