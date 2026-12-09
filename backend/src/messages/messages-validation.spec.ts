/**
 * Reliability round — item 7 (input validation) + item 8c (bad ids → 404).
 *
 * Fail-first: these tests pin the contract BEFORE the fix —
 *   - a text message with empty / whitespace-only / missing content → 400
 *   - an image / video / voice / file message without mediaId → 400
 *   - legitimate messages (text with content, media with mediaId) still pass
 *   - DOLPHIN messages with empty content keep working (existing behaviour)
 *   - block enforcement (security round C) still refuses blocked sends
 *   - a malformed (non-UUID) message id → 404 'Message not found', never 500
 *   - a malformed replyToId never 500s — it resolves to replyTo: null
 */
import { MessagesService } from './messages.service';
import { MessageType } from './dto';
import { InMemoryConversationRepository, InMemoryMessageRepository, InMemoryUserRepository } from '../database/in-memory-repositories';
import { InMemoryOfflineQueueStore } from '../database/offline-queue-store';
import { ConversationsService } from '../conversations/conversations.service';
import { ConversationType } from '../conversations/dto';

describe('MessagesService.send — input validation (reliability item 7)', () => {
  function build() {
    return new MessagesService(new InMemoryMessageRepository(), new InMemoryOfflineQueueStore());
  }

  it.each([
    ['empty string', ''],
    ['whitespace only', '   \n\t  '],
    ['missing content', undefined],
  ])('rejects a text message with %s (400)', async (_label, content) => {
    const s = build();
    await expect(s.send('c1', 'u1', MessageType.TEXT, content)).rejects.toThrow(
      /non-empty content/,
    );
  });

  it.each([MessageType.IMAGE, MessageType.VIDEO, MessageType.VOICE, MessageType.FILE])(
    'rejects a %s message without mediaId (400)',
    async (type) => {
      const s = build();
      await expect(s.send('c1', 'u1', type)).rejects.toThrow(/mediaId/);
      await expect(s.send('c1', 'u1', type, 'a caption but no media')).rejects.toThrow(/mediaId/);
    },
  );

  it('still accepts legitimate messages', async () => {
    const s = build();
    const text = await s.send('c1', 'u1', MessageType.TEXT, 'hello');
    expect(text.content).toBe('hello');
    // No MediaService wired in this construction: the media gate is
    // skipped, so a media message WITH a mediaId passes (the gate
    // itself — ready + owned — is covered by the media specs).
    const image = await s.send('c1', 'u1', MessageType.IMAGE, 'caption', 'media-1');
    expect(image.mediaId).toBe('media-1');
    // A text message carrying a mediaId is unchanged (not rejected).
    const textWithMedia = await s.send('c1', 'u1', MessageType.TEXT, 'see this', 'media-1');
    expect(textWithMedia.content).toBe('see this');
  });

  it('DOLPHIN messages with empty content keep working (existing behaviour)', async () => {
    const s = build();
    const d = await s.send('c1', 'u1', MessageType.DOLPHIN, '');
    expect(d.type).toBe(MessageType.DOLPHIN);
  });

  it('block enforcement still refuses a blocked send (security round C)', async () => {
    const users = new InMemoryUserRepository();
    const u1 = await users.create({ email: 'b1@blablax.local', displayName: 'B1' });
    const u2 = await users.create({ email: 'b2@blablax.local', displayName: 'B2' });
    const convs = new ConversationsService(new InMemoryConversationRepository(), new InMemoryMessageRepository());
    const dm = await convs.create(u1.id, ConversationType.DM, [u2.id]);
    const repo = new InMemoryMessageRepository();
    const s = new MessagesService(repo, new InMemoryOfflineQueueStore(), convs, undefined, undefined, undefined, users);
    await users.block(u2.id, u1.id); // u2 blocked u1
    await expect(
      s.send(dm.id, u1.id, MessageType.TEXT, 'hello', undefined, undefined, [u1.id, u2.id]),
    ).rejects.toThrow(/blocked/);
    expect(await repo.list(dm.id, 50)).toHaveLength(0);
  });
});

describe('MessagesService — malformed ids (reliability item 8c)', () => {
  async function setup() {
    const convRepo = new InMemoryConversationRepository();
    const convs = new ConversationsService(convRepo, new InMemoryMessageRepository());
    const conv = await convs.create('u1', ConversationType.GROUP, ['u2'], 'Team');
    const repo = new InMemoryMessageRepository();
    const s = new MessagesService(repo, new InMemoryOfflineQueueStore(), convs);
    const m = await s.send(conv.id, 'u1', MessageType.TEXT, 'hi');
    return { conv, repo, s, m };
  }

  it.each(['edit', 'delete', 'markRead', 'markDelivered', 'toggleReaction', 'toggleStar', 'getReceipts'])(
    '%s with a non-UUID id → 404, never 500',
    async (op) => {
      const { conv, s } = await setup();
      const run = () => {
        switch (op) {
          case 'edit': return s.edit('not-a-uuid', 'u1', 'x');
          case 'delete': return s.delete('not-a-uuid', 'u1');
          case 'markRead': return s.markRead('not-a-uuid', 'u1');
          case 'markDelivered': return s.markDelivered('not-a-uuid', 'u1');
          case 'toggleReaction': return s.toggleReaction('not-a-uuid', conv.id, 'u1', '❤️');
          case 'toggleStar': return s.toggleStar('not-a-uuid', conv.id, 'u1');
          default: return s.getReceipts('not-a-uuid', 'u1');
        }
      };
      await expect(run()).rejects.toThrow('Message not found');
    },
  );

  it('list with a non-UUID `before` anchor → 404, never 500', async () => {
    const { conv, s } = await setup();
    await expect(s.list(conv.id, 50, 'u1', 'not-a-uuid')).rejects.toThrow('Message not found');
  });

  it('send with a non-UUID replyToId never 500s — the quote resolves to null', async () => {
    const { conv, s } = await setup();
    const reply = await s.send(conv.id, 'u2', MessageType.TEXT, 'ghost quote', undefined, 'not-a-uuid');
    expect(reply.replyTo).toBeNull();
  });
});
