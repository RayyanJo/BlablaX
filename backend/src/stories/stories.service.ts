import { BadRequestException, ForbiddenException, Inject, Injectable, NotFoundException, Optional } from '@nestjs/common';
import { STORY_REPOSITORY, StoryRepository, USER_REPOSITORY, UserRepository } from '../database/repositories';
import { MediaService } from '../media/media.service';

/** Canonical UUID shape (v1–v5). Pg throws a 500 on a non-UUID id sent to a uuid column, so ids from the URL are validated against this first and 404 instead (same rule as conversations / users). */
const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export type StoryMediaType = 'image' | 'video';
export interface Story {
  id: string;
  userId: string;
  mediaAssetId: string;
  mediaType: StoryMediaType;
  caption?: string;
  createdAt: Date;
  expiresAt: Date;
}
/** One story as returned to clients: the media is always a fresh presigned GET URL (null when it cannot be produced, e.g. S3 unconfigured). */
export interface StoryView {
  id: string;
  mediaUrl: string | null;
  mediaType: StoryMediaType;
  caption?: string;
  createdAt: Date;
  expiresAt: Date;
}
export interface StoryFeedGroup {
  user: { id: string; displayName: string; avatarUrl?: string };
  stories: StoryView[];
}

/** Stories live 24 hours from creation. */
export const STORY_TTL_MS = 24 * 60 * 60 * 1000;
export const MAX_STORY_CAPTION_LENGTH = 500;

/**
 * StoriesService — 24h ephemeral stories (Phase 1 batch B, migration 008).
 *
 * - A story references a ready media asset the caller owns; its mediaType
 *   is copied from the asset (only image/video assets can be stories).
 * - expires_at is created_at + 24h; expired stories are never listed
 *   (feed/mine filter on expires_at > now() at read time, so no sweeper
 *   is needed) and the row is hard-deleted by DELETE (the asset stays).
 * - No view tracking in v1 (follow-up, deliberately not built).
 * - mediaUrl is a fresh presigned GET per story, resolved at read time.
 */
@Injectable()
export class StoriesService {
  constructor(
    @Inject(STORY_REPOSITORY) private readonly repo: StoryRepository,
    @Optional() @Inject(USER_REPOSITORY) private readonly users?: UserRepository,
    @Optional() private readonly media?: MediaService,
  ) {}

  async create(userId: string, mediaId: string, caption?: string): Promise<Story> {
    if (caption !== undefined && caption.length > MAX_STORY_CAPTION_LENGTH) {
      throw new BadRequestException(`Caption must be at most ${MAX_STORY_CAPTION_LENGTH} characters`);
    }
    if (!this.media) throw new Error('Stories require MediaService (not wired).');
    const asset = await this.media.requireReadyOwnedAsset(mediaId, userId);
    if (asset.mediaType !== 'image' && asset.mediaType !== 'video') {
      throw new BadRequestException('Only image or video assets can be posted as stories');
    }
    const expiresAt = new Date(Date.now() + STORY_TTL_MS);
    return this.repo.create({ userId, mediaAssetId: mediaId, mediaType: asset.mediaType, caption, expiresAt });
  }

  /**
   * The story feed: unexpired stories grouped by user — the caller's own
   * group first, then other users by their latest story (newest first).
   * Stories inside a group are newest first. Users that cannot be
   * resolved are skipped (never surfaced with a bare id).
   */
  async feed(viewerId: string): Promise<StoryFeedGroup[]> {
    const stories = await this.repo.listUnexpired(new Date());
    const byUser = new Map<string, Story[]>();
    for (const s of stories) {
      const list = byUser.get(s.userId) ?? [];
      list.push(s);
      byUser.set(s.userId, list);
    }
    const groups: StoryFeedGroup[] = [];
    for (const [userId, list] of byUser) {
      const user = await this.users?.findById(userId).catch(() => undefined);
      if (!user) continue;
      groups.push({ user: await this.toFeedUser(user), stories: await this.toViews(list) });
    }
    groups.sort((a, b) => {
      if (a.user.id === viewerId) return -1;
      if (b.user.id === viewerId) return 1;
      const latestA = Math.max(...a.stories.map((s) => new Date(s.createdAt).getTime()));
      const latestB = Math.max(...b.stories.map((s) => new Date(s.createdAt).getTime()));
      return latestB - latestA;
    });
    return groups;
  }

  /** The caller's own unexpired stories, newest first (flat list). */
  async mine(userId: string): Promise<StoryView[]> {
    return this.toViews(await this.repo.listUnexpiredForUser(userId, new Date()));
  }

  /** Hard delete, owner only — 404 when missing or owned by someone else (fail closed, never leak existence). A malformed id 404s here instead of letting Pg throw a 500 on the uuid column (reliability round, item 8c). */
  async remove(id: string, userId: string): Promise<{ deleted: boolean; storyId: string }> {
    if (!UUID_RE.test(id)) throw new NotFoundException('Story not found');
    const story = await this.repo.findById(id);
    if (!story || story.userId !== userId) throw new NotFoundException('Story not found');
    await this.repo.delete(id);
    return { deleted: true, storyId: id };
  }

  private async toViews(stories: Story[]): Promise<StoryView[]> {
    const out: StoryView[] = [];
    for (const s of stories) {
      let mediaUrl: string | null = null;
      if (this.media) {
        const asset = await this.media.findAssetById(s.mediaAssetId).catch(() => undefined);
        if (asset && asset.status === 'ready') mediaUrl = await this.media.presignedGetUrl(asset);
      }
      out.push({ id: s.id, mediaUrl, mediaType: s.mediaType, caption: s.caption, createdAt: s.createdAt, expiresAt: s.expiresAt });
    }
    return out;
  }

  private async toFeedUser(user: { id: string; displayName: string; avatarUrl?: string }): Promise<StoryFeedGroup['user']> {
    const out: StoryFeedGroup['user'] = { id: user.id, displayName: user.displayName };
    const resolved = await this.media?.resolveAvatarUrl(user.avatarUrl);
    if (resolved !== undefined) out.avatarUrl = resolved;
    else if (user.avatarUrl !== undefined && !MediaService.isAvatarMediaRef(user.avatarUrl)) out.avatarUrl = user.avatarUrl;
    return out;
  }
}
