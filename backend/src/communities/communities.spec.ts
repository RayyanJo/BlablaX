/**
 * Communities & channels spec (Phase 5–8).
 *
 * Service-level: community create/list, member add (owner/admin only),
 * channel create/list inside a community, channel membership/roles, and
 * posting to a channel reusing MessagesService. HTTP-level: the same
 * flows behind JWT auth, plus 401 without a token.
 */
import { CommunitiesService } from './communities.service';
import { ConversationsService } from '../conversations/conversations.service';
import { MessagesService } from '../messages/messages.service';
import { InMemoryConversationRepository } from '../database/in-memory-repositories';
import { InMemoryMessageRepository } from '../database/in-memory-repositories';
import { InMemoryOfflineQueueStore } from '../database/offline-queue-store';
import { ConversationType } from '../conversations/dto';
import { MessageType } from '../messages/dto';
import { closeTestApp, createTestApp, http, registerUser, TestApp } from '../test-utils';
import { MEDIA_REPOSITORY } from '../database/repositories';
import type { MediaRepository } from '../database/repositories';

function buildService() {
  const convs = new ConversationsService(new InMemoryConversationRepository(), new InMemoryMessageRepository());
  const msgs = new MessagesService(new InMemoryMessageRepository(), new InMemoryOfflineQueueStore(), convs);
  return { convs, msgs, svc: new CommunitiesService(convs, msgs) };
}

describe('CommunitiesService', () => {
  it('creates communities, adds members, creates channels, and posts to them', async () => {
    const { svc } = buildService();
    const community = await svc.createCommunity('u1', 'Photography', 'Shutter club');
    expect(community.ownerId).toBe('u1');
    expect(await svc.listCommunities('u1')).toHaveLength(1);
    expect(await svc.listCommunities('u2')).toHaveLength(0);

    await svc.addCommunityMember(community.id, 'u1', 'u2');
    expect(await svc.listCommunities('u2')).toHaveLength(1);

    // A plain member cannot add members.
    await expect(svc.addCommunityMember(community.id, 'u2', 'u3')).rejects.toThrow(/Only community owners/);

    const channel = await svc.createChannel(community.id, 'u1', 'general', 'All things photo');
    expect(channel.communityId).toBe(community.id);
    expect(channel.conversationId).toBeTruthy();
    expect(await svc.listChannels(community.id, 'u2')).toHaveLength(1);

    // Posting reuses the messages service: the message lands in the
    // channel's backing conversation and is listed there.
    const posted = await svc.postToChannel(channel.id, 'u2', MessageType.TEXT, 'Hello channel!');
    expect(posted.content).toBe('Hello channel!');
    const messages = await svc.listChannelMessages(channel.id, 'u1');
    expect(messages).toHaveLength(1);
    expect(messages[0].id).toBe(posted.id);

    // Channel membership/roles reuse conversation participants.
    const members = await svc.listChannelMembers(channel.id, 'u1');
    expect(members.map((m) => m.userId).sort()).toEqual(['u1', 'u2']);
    await svc.addChannelMember(channel.id, 'u1', 'u3', 'admin');
    expect((await svc.listChannelMembers(channel.id, 'u1')).map((m) => m.userId)).toContain('u3');

    // Non-members cannot read or post.
    await expect(svc.getChannel(channel.id, 'u9')).rejects.toThrow(/Not a member/);
    await expect(svc.postToChannel(channel.id, 'u9', MessageType.TEXT, 'intruder')).rejects.toThrow(/Not a member/);
  });

  it('refuses channel creation by non-members', async () => {
    const { svc } = buildService();
    const community = await svc.createCommunity('u1', 'Secret');
    await expect(svc.createChannel(community.id, 'u2', 'nope')).rejects.toThrow(/Not a member/);
    await expect(svc.createCommunity('u1', '  ')).rejects.toThrow();
  });
});

describe('CommunitiesController (HTTP)', () => {
  let t: TestApp;
  beforeEach(async () => { t = await createTestApp(); });
  afterEach(async () => { await closeTestApp(t); });

  it('requires auth and runs the community → channel → post flow', async () => {
    await http(t).get('/api/v1/communities').expect(401);
    const u1 = await registerUser(t, 'comm-owner@blablax.test');
    const u2 = await registerUser(t, 'comm-member@blablax.test');

    const community = await http(t)
      .post('/api/v1/communities')
      .set('Authorization', `Bearer ${u1.token}`)
      .send({ name: 'Devs', description: 'Developers' })
      .expect(201);
    const channel = await http(t)
      .post(`/api/v1/communities/${community.body.id}/channels`)
      .set('Authorization', `Bearer ${u1.token}`)
      .send({ name: 'announcements' })
      .expect(201);
    // u2 is not a member yet: posting is forbidden.
    await http(t)
      .post(`/api/v1/channels/${channel.body.id}/messages`)
      .set('Authorization', `Bearer ${u2.token}`)
      .send({ type: 'text', content: 'hello?' })
      .expect(403);
    // Owner adds u2, then u2 can post and read.
    await http(t)
      .post(`/api/v1/communities/${community.body.id}/members`)
      .set('Authorization', `Bearer ${u1.token}`)
      .send({ userId: u2.userId })
      .expect(201);
    await http(t)
      .post(`/api/v1/channels/${channel.body.id}/messages`)
      .set('Authorization', `Bearer ${u2.token}`)
      .send({ type: 'text', content: 'hello!' })
      .expect(201);
    const listed = await http(t)
      .get(`/api/v1/channels/${channel.body.id}/messages`)
      .set('Authorization', `Bearer ${u1.token}`)
      .expect(200);
    expect(listed.body).toHaveLength(1);
    expect(listed.body[0].content).toBe('hello!');
  });
});

describe('POST /channels/:id/messages — accepted request shape (reliability item 10)', () => {
  let t: TestApp;
  beforeEach(async () => { t = await createTestApp(); });
  afterEach(async () => { await closeTestApp(t); });

  async function channelWithMember() {
    const u1 = await registerUser(t, 'shape-owner@blablax.test');
    const u2 = await registerUser(t, 'shape-member@blablax.test');
    const community = await http(t)
      .post('/api/v1/communities')
      .set('Authorization', `Bearer ${u1.token}`)
      .send({ name: 'Devs' })
      .expect(201);
    const channel = await http(t)
      .post(`/api/v1/communities/${community.body.id}/channels`)
      .set('Authorization', `Bearer ${u1.token}`)
      .send({ name: 'announcements' })
      .expect(201);
    await http(t)
      .post(`/api/v1/communities/${community.body.id}/members`)
      .set('Authorization', `Bearer ${u1.token}`)
      .send({ userId: u2.userId })
      .expect(201);
    return { u1, u2, channelId: channel.body.id as string };
  }

  it('the correct shape succeeds: {type: "text", content} → 201', async () => {
    const { u2, channelId } = await channelWithMember();
    const posted = await http(t)
      .post(`/api/v1/channels/${channelId}/messages`)
      .set('Authorization', `Bearer ${u2.token}`)
      .send({ type: 'text', content: 'hello channel!' })
      .expect(201);
    expect(posted.body.content).toBe('hello channel!');
    expect(posted.body.type).toBe('text');
  });

  it('a media message with a ready owned asset succeeds', async () => {
    const { u2, channelId } = await channelWithMember();
    const mediaRepo: MediaRepository = t.app.get(MEDIA_REPOSITORY);
    const asset = await mediaRepo.create({
      s3Key: `${u2.userId}/2026-12-09/pic.png`,
      ownerId: u2.userId,
      mimeType: 'image/png',
      fileName: 'pic.png',
      fileSizeBytes: 100,
      mediaType: 'image',
    });
    await mediaRepo.markReady(asset.id);
    const posted = await http(t)
      .post(`/api/v1/channels/${channelId}/messages`)
      .set('Authorization', `Bearer ${u2.token}`)
      .send({ type: 'image', mediaId: asset.id })
      .expect(201);
    expect(posted.body.mediaId).toBe(asset.id);
  });

  it('wrong shapes → 400: missing type, wrong enum value, extra field, empty text, media without mediaId', async () => {
    const { u2, channelId } = await channelWithMember();
    const url = `/api/v1/channels/${channelId}/messages`;
    const auth = { Authorization: `Bearer ${u2.token}` };
    // No `type` at all.
    await http(t).post(url).set(auth).send({ content: 'hi' }).expect(400);
    // Uppercase / unknown enum value.
    await http(t).post(url).set(auth).send({ type: 'TEXT', content: 'hi' }).expect(400);
    await http(t).post(url).set(auth).send({ type: 'message', content: 'hi' }).expect(400);
    // Extra field — the global ValidationPipe forbids non-whitelisted fields.
    await http(t).post(url).set(auth).send({ type: 'text', content: 'hi', senderId: u2.userId }).expect(400);
    // Empty text / media without mediaId (item-7 validation, shared path).
    await http(t).post(url).set(auth).send({ type: 'text', content: '   ' }).expect(400);
    await http(t).post(url).set(auth).send({ type: 'image' }).expect(400);
  });
});
