/**
 * Fix round 3 — regression coverage for the three live-confirmed bugs
 * reported by Instinct (2026-12-09) and verified against the live backend:
 *
 *   1. Outsider mark-read: POST /conversations/:id/messages/:mid/read
 *      (and /delivered) let a NON-participant mark a message read
 *      (201 + their id in readBy). Must 403, at the controller AND in
 *      the service (defence in depth, same pattern as getReceipts).
 *   2. Reply to a missing message: POST a message with replyToId of a
 *      random UUID returned 500. Must 404. Replying to a soft-deleted
 *      message stays as before: 201 with replyTo null (silent).
 *
 * Written fail-first: every "must" test below failed on the old code
 * (outsider read 201, reply-to-missing 500) and passes after the fix.
 */
import { ForbiddenException, NotFoundException } from '@nestjs/common';
import { closeTestApp, createTestApp, http, registerUser, TestApp } from '../test-utils';
import { MessagesService } from './messages.service';
import { MessageType } from './dto';
import { InMemoryConversationRepository, InMemoryMessageRepository } from '../database/in-memory-repositories';
import { InMemoryOfflineQueueStore } from '../database/offline-queue-store';
import { ConversationsService } from '../conversations/conversations.service';
import { ConversationType } from '../conversations/dto';

describe('Fix round 3 — outsider read receipts + reply-to-missing', () => {
  let t: TestApp;
  beforeAll(async () => { t = await createTestApp(); });
  afterAll(async () => { await closeTestApp(t); });

  async function groupWithMessage() {
    const a = await registerUser(t, `r3-a-${Date.now()}-${Math.random().toString(36).slice(2, 8)}@blablax.test`);
    const b = await registerUser(t, `r3-b-${Date.now()}-${Math.random().toString(36).slice(2, 8)}@blablax.test`);
    const outsider = await registerUser(t, `r3-c-${Date.now()}-${Math.random().toString(36).slice(2, 8)}@blablax.test`);
    const conv = await http(t)
      .post('/api/v1/conversations')
      .set('Authorization', `Bearer ${a.token}`)
      .send({ type: 'group', participantIds: [b.userId], title: 'Team' })
      .expect(201);
    const sent = await http(t)
      .post(`/api/v1/conversations/${conv.body.id}/messages`)
      .set('Authorization', `Bearer ${a.token}`)
      .send({ type: 'text', content: 'hello world' })
      .expect(201);
    return { a, b, outsider, convId: conv.body.id as string, messageId: sent.body.id as string };
  }

  describe('1. outsider mark-read / mark-delivered → 403 (HTTP)', () => {
    it('outsider POST .../read → 403 and their id never lands in readBy', async () => {
      const { a, outsider, convId, messageId } = await groupWithMessage();
      await http(t)
        .post(`/api/v1/conversations/${convId}/messages/${messageId}/read`)
        .set('Authorization', `Bearer ${outsider.token}`)
        .expect(403);
      const list = await http(t)
        .get(`/api/v1/conversations/${convId}/messages`)
        .set('Authorization', `Bearer ${a.token}`)
        .expect(200);
      const msg = list.body.find((m: any) => m.id === messageId);
      expect(msg.readBy).not.toContain(outsider.userId);
    });

    it('outsider POST .../delivered → 403', async () => {
      const { outsider, convId, messageId } = await groupWithMessage();
      await http(t)
        .post(`/api/v1/conversations/${convId}/messages/${messageId}/delivered`)
        .set('Authorization', `Bearer ${outsider.token}`)
        .expect(403);
    });

    it('participant read still works → 201 and lands in readBy', async () => {
      const { a, b, convId, messageId } = await groupWithMessage();
      const res = await http(t)
        .post(`/api/v1/conversations/${convId}/messages/${messageId}/read`)
        .set('Authorization', `Bearer ${b.token}`)
        .expect(201);
      expect(res.body.readBy).toContain(b.userId);
      expect(a).toBeDefined();
    });

    it('outsider read on a conversation that does not exist → 404 (not 403)', async () => {
      const { outsider } = await groupWithMessage();
      await http(t)
        .post('/api/v1/conversations/00000000-0000-4000-8000-000000000000/messages/00000000-0000-4000-8000-000000000001/read')
        .set('Authorization', `Bearer ${outsider.token}`)
        .expect(404);
    });
  });

  describe('1b. outsider mark-read / mark-delivered → 403 (service, defence in depth)', () => {
    async function serviceSetup() {
      const repo = new InMemoryMessageRepository();
      const queue = new InMemoryOfflineQueueStore();
      const convs = new ConversationsService(new InMemoryConversationRepository(), new InMemoryMessageRepository());
      const u1 = { id: '11111111-1111-4111-8111-111111111111' };
      const u2 = { id: '22222222-2222-4222-8222-222222222222' };
      const outsider = { id: '33333333-3333-4333-8333-333333333333' };
      const conv = await convs.create(u1.id, ConversationType.GROUP, [u2.id], 'Team');
      const s = new MessagesService(repo, queue, convs);
      const sent = await s.send(conv.id, u1.id, MessageType.TEXT, 'hi', undefined, undefined, [u1.id, u2.id]);
      return { s, conv, sent, u1, u2, outsider };
    }

    it('service markRead as outsider → 403 and readBy untouched', async () => {
      const { s, sent, outsider } = await serviceSetup();
      await expect(s.markRead(sent.id, outsider.id)).rejects.toThrow(ForbiddenException);
      const after = await s.list(sent.conversationId);
      expect(after[0].readBy).not.toContain(outsider.id);
    });

    it('service markDelivered as outsider → 403', async () => {
      const { s, sent, outsider } = await serviceSetup();
      await expect(s.markDelivered(sent.id, outsider.id)).rejects.toThrow(ForbiddenException);
    });

    it('service markRead as participant still works', async () => {
      const { s, sent, u2 } = await serviceSetup();
      const updated = await s.markRead(sent.id, u2.id);
      expect(updated.readBy).toContain(u2.id);
    });

    it('service markRead on a missing message → 404', async () => {
      const { s, u2 } = await serviceSetup();
      await expect(s.markRead('00000000-0000-4000-8000-000000000000', u2.id)).rejects.toThrow(NotFoundException);
    });
  });

  describe('2. reply to a missing message → 404, never 500 (HTTP)', () => {
    it('replyToId of a random (well-formed) UUID → 404 and nothing is saved', async () => {
      const { a, convId } = await groupWithMessage();
      await http(t)
        .post(`/api/v1/conversations/${convId}/messages`)
        .set('Authorization', `Bearer ${a.token}`)
        .send({ type: 'text', content: 'reply to ghost', replyToId: '00000000-0000-4000-8000-000000000000' })
        .expect(404);
      const list = await http(t)
        .get(`/api/v1/conversations/${convId}/messages`)
        .set('Authorization', `Bearer ${a.token}`)
        .expect(200);
      expect(list.body.some((m: any) => m.content === 'reply to ghost')).toBe(false);
    });

    it('replyToId of a message from ANOTHER conversation → 404', async () => {
      const { a, b, convId } = await groupWithMessage();
      const other = await http(t)
        .post('/api/v1/conversations')
        .set('Authorization', `Bearer ${a.token}`)
        .send({ type: 'group', participantIds: [b.userId], title: 'Other' })
        .expect(201);
      const foreign = await http(t)
        .post(`/api/v1/conversations/${other.body.id}/messages`)
        .set('Authorization', `Bearer ${a.token}`)
        .send({ type: 'text', content: 'foreign message' })
        .expect(201);
      await http(t)
        .post(`/api/v1/conversations/${convId}/messages`)
        .set('Authorization', `Bearer ${a.token}`)
        .send({ type: 'text', content: 'cross reply', replyToId: foreign.body.id })
        .expect(404);
    });

    it('reply to a soft-DELETED message stays as before: 201 with replyTo null', async () => {
      const { a, convId, messageId } = await groupWithMessage();
      await http(t)
        .delete(`/api/v1/conversations/${convId}/messages/${messageId}`)
        .set('Authorization', `Bearer ${a.token}`)
        .expect(200);
      const res = await http(t)
        .post(`/api/v1/conversations/${convId}/messages`)
        .set('Authorization', `Bearer ${a.token}`)
        .send({ type: 'text', content: 'reply to deleted', replyToId: messageId })
        .expect(201);
      expect(res.body.replyTo).toBeNull();
    });

    it('reply to an existing message still works → 201 with the quote', async () => {
      const { a, convId, messageId } = await groupWithMessage();
      const res = await http(t)
        .post(`/api/v1/conversations/${convId}/messages`)
        .set('Authorization', `Bearer ${a.token}`)
        .send({ type: 'text', content: 'real reply', replyToId: messageId })
        .expect(201);
      expect(res.body.replyTo).not.toBeNull();
      expect(res.body.replyTo.id).toBe(messageId);
      expect(res.body.replyTo.content).toBe('hello world');
    });
  });
});
