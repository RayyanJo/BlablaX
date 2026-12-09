import { Inject, Injectable, BadRequestException, NotFoundException, Optional } from '@nestjs/common';
import { USER_REPOSITORY, UserRepository } from '../database/repositories';
import { isPlanName } from '../subscriptions/plans';
import { MediaService } from '../media/media.service';
/** Strict UUID shape: Pg throws a 500 on a malformed uuid, so ids from the URL 404 here first (same rule as conversations). */
const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
export type UserRole = 'user' | 'moderator' | 'admin';
export interface PrivacySettings { showLastSeen: boolean; allowAiInGroups: boolean; allowMessagesFromStrangers: boolean; }
export interface UserRecord { id: string; email: string; displayName: string; bio?: string; avatarUrl?: string; role: UserRole; /** Null for Google-only accounts (no password). */ passwordHash: string | null; privacy: PrivacySettings; createdAt: Date; banned?: boolean; /** Subscription plan; 'free' when unset. Quota dimensions only — no prices (see src/subscriptions/plans.ts). */ plan?: string; /** Google `sub` for accounts created or linked via Google sign-in. */ googleId?: string; /** 'email' (default) or 'google'. */ provider?: string; }
export interface BlockRecord { id: string; blockerId: string; targetUserId: string; reason?: string; createdAt: Date; }
export interface ReportRecord { id: string; reporterId: string; targetUserId: string; reason: string; createdAt: Date; status: 'open' | 'reviewed' | 'actioned'; }
/**
 * UsersService — business rules + exceptions only; persistence lives in the
 * injected UserRepository (Postgres when DATABASE_URL is set, otherwise the
 * clearly-labelled in-memory fallback — see src/database/).
 */
@Injectable()
export class UsersService {
  constructor(
    @Inject(USER_REPOSITORY) private readonly repo: UserRepository,
    // Optional so older unit tests keep working: avatar resolution needs
    // MediaService; without it a `media:` avatar reference is omitted
    // (never leaked raw) and plain https avatars pass through.
    @Optional() private readonly media?: MediaService,
  ) {}
  create(data: { email: string; displayName: string; passwordHash?: string | null; googleId?: string; provider?: string }): Promise<UserRecord> {
    return this.repo.create(data);
  }
  findByEmail(email: string): Promise<UserRecord | undefined> { return this.repo.findByEmail(email); }
  findByGoogleId(googleId: string): Promise<UserRecord | undefined> { return this.repo.findByGoogleId(googleId); }
  linkGoogleId(id: string, googleId: string): Promise<UserRecord | undefined> { return this.repo.linkGoogleId(id, googleId); }
  findById(id: string): Promise<UserRecord | undefined> { return this.repo.findById(id); }
  list(): Promise<UserRecord[]> { return this.repo.list(); }
  /** Case-insensitive match on email / displayName. */
  search(query: string): Promise<UserRecord[]> { return this.repo.search(query); }
  async setPlan(id: string, plan: string): Promise<UserRecord> {
    if (!isPlanName(plan)) throw new BadRequestException(`Unknown plan "${plan}".`);
    const u = await this.repo.setPlan(id, plan); if (!u) throw new NotFoundException('User not found'); return u;
  }
  async updateProfile(id: string, patch: Partial<Pick<UserRecord, 'displayName' | 'bio' | 'avatarUrl'>>): Promise<UserRecord> {
    const u = await this.repo.updateProfile(id, patch); if (!u) throw new NotFoundException('User not found'); return u;
  }
  /**
   * Set the caller's avatar from a ready media asset they own (same
   * gate as message media: exists + ready + owned, else 400). The
   * avatar is stored as the `media:<assetId>` reference — never the
   * presigned URL itself (those expire in 15 minutes) — and resolved
   * to a fresh URL at serialization time (see publicViewResolved).
   */
  async setAvatar(id: string, mediaId: string): Promise<UserRecord> {
    if (!this.media) throw new Error('Setting a media avatar requires MediaService (not wired).');
    await this.media.requireReadyOwnedAsset(mediaId, id);
    const u = await this.repo.updateProfile(id, { avatarUrl: MediaService.avatarRefFor(mediaId) });
    if (!u) throw new NotFoundException('User not found');
    return u;
  }
  async updatePrivacy(id: string, patch: Partial<PrivacySettings>): Promise<PrivacySettings> {
    const p = await this.repo.updatePrivacy(id, patch); if (!p) throw new NotFoundException('User not found'); return p;
  }
  async setRole(id: string, role: UserRole): Promise<UserRecord> {
    const u = await this.repo.setRole(id, role); if (!u) throw new NotFoundException('User not found'); return u;
  }
  async setBanned(id: string, banned: boolean): Promise<UserRecord> {
    const u = await this.repo.setBanned(id, banned); if (!u) throw new NotFoundException('User not found'); return u;
  }
  async block(blockerId: string, targetUserId: string, reason?: string): Promise<BlockRecord> {
    await this.require(blockerId); await this.require(targetUserId);
    return this.repo.block(blockerId, targetUserId, reason);
  }
  isBlocked(a: string, b: string): Promise<boolean> { return this.repo.isBlocked(a, b); }
  /**
   * Users the caller blocked (GET /users/blocked), newest block
   * first. Each entry is the blocked user's QR-safe public view plus
   * when the block was created and the optional reason — never email,
   * plan or role. A block whose target row is gone (should not
   * happen: blocks cascade on user delete) is skipped.
   */
  async listBlocked(blockerId: string): Promise<Array<{ id: string; displayName: string; bio?: string; avatarUrl?: string; blockedAt: Date; reason?: string }>> {
    await this.require(blockerId);
    const blocks = await this.repo.listBlocked(blockerId);
    const out: Array<{ id: string; displayName: string; bio?: string; avatarUrl?: string; blockedAt: Date; reason?: string }> = [];
    for (const b of blocks) {
      const u = await this.repo.findById(b.targetUserId);
      if (!u) continue;
      out.push({ ...(await this.safePublicViewResolved(u)), blockedAt: b.createdAt, reason: b.reason });
    }
    return out;
  }
  /**
   * Unblock a user (DELETE /users/block/:userId). Idempotent:
   * `{unblocked: false}` when there was no block to remove. 404 when
   * either user does not exist. Unblocking does NOT restore any
   * conversation — a DM deleted while blocked stays deleted, and a
   * DM that still exists becomes usable again.
   */
  async unblock(blockerId: string, targetUserId: string): Promise<{ unblocked: boolean }> {
    await this.require(blockerId); await this.require(targetUserId);
    return { unblocked: await this.repo.unblock(blockerId, targetUserId) };
  }
  async report(reporterId: string, targetUserId: string, reason: string): Promise<ReportRecord> {
    await this.require(reporterId); await this.require(targetUserId);
    return this.repo.report(reporterId, targetUserId, reason);
  }
  listReports(): Promise<ReportRecord[]> { return this.repo.listReports(); }
  async resolveReport(id: string, status: 'reviewed' | 'actioned'): Promise<ReportRecord> {
    const r = await this.repo.resolveReport(id, status); if (!r) throw new NotFoundException('Report not found'); return r;
  }
  /**
   * Sync view (no password hash). A `media:<id>` avatar reference is
   * NOT a usable URL, so it is omitted here rather than leaked raw;
   * use publicViewResolved when a fresh presigned URL is needed.
   * Plain https avatars pass through unchanged.
   */
  publicView(u: UserRecord) {
    const { passwordHash: _h, avatarUrl, ...rest } = u;
    if (avatarUrl !== undefined && !MediaService.isAvatarMediaRef(avatarUrl)) return { ...rest, avatarUrl };
    return rest;
  }
  /**
   * publicView with the avatar resolved: a `media:<id>` reference
   * becomes a fresh presigned GET URL; an unresolvable reference is
   * omitted (never leaked raw). Plain https avatars pass through.
   * The sync publicView keeps returning the stored value, minus a
   * media reference (admin views) — it must never leak the marker.
   */
  async publicViewResolved(u: UserRecord): Promise<Omit<UserRecord, 'passwordHash'>> {
    const view = this.publicView(u);
    if (u.avatarUrl === undefined) return view;
    const resolved = await this.resolveAvatar(u.avatarUrl);
    if (resolved === undefined) return view; // unresolvable media ref stays omitted (publicView already stripped it)
    return { ...view, avatarUrl: resolved };
  }
  /** Resolve one stored avatar value (plain URL passes through; media ref -> fresh presigned URL or undefined). */
  async resolveAvatar(stored?: string): Promise<string | undefined> {
    if (!stored) return undefined;
    if (!MediaService.isAvatarMediaRef(stored)) return stored;
    return this.media ? this.media.resolveAvatarUrl(stored) : undefined;
  }
  /**
   * The QR-safe public profile: ONLY id, displayName, bio, avatarUrl —
   * NEVER email, phone, role, plan or any other private field. bio /
   * avatarUrl are omitted entirely when the record has none (the app's
   * QR scan shows just a name + optional bio/avatar). A `media:<id>`
   * avatar reference is omitted here (it is not a URL); use
   * safePublicViewResolved for the resolved URL. Used by
   * GET /users/:id/public.
   */
  safePublicView(u: UserRecord): { id: string; displayName: string; bio?: string; avatarUrl?: string } {
    const out: { id: string; displayName: string; bio?: string; avatarUrl?: string } = { id: u.id, displayName: u.displayName };
    if (u.bio !== undefined) out.bio = u.bio;
    if (u.avatarUrl !== undefined && !MediaService.isAvatarMediaRef(u.avatarUrl)) out.avatarUrl = u.avatarUrl;
    return out;
  }
  /** safePublicView with the avatar resolved to a fresh presigned GET URL (omitted when unresolvable). */
  async safePublicViewResolved(u: UserRecord): Promise<{ id: string; displayName: string; bio?: string; avatarUrl?: string }> {
    const view = this.safePublicView(u);
    if (u.avatarUrl === undefined) return view;
    const resolved = await this.resolveAvatar(u.avatarUrl);
    if (resolved === undefined) return view;
    return { ...view, avatarUrl: resolved };
  }
  /** Public profile for any user (QR scan / add-friend): 404 when unknown, or when the id is not a UUID (Pg would 500). */
  async getPublicProfile(id: string): Promise<{ id: string; displayName: string; bio?: string; avatarUrl?: string }> {
    if (!UUID_RE.test(id)) throw new NotFoundException('User not found');
    const u = await this.repo.findById(id); if (!u) throw new NotFoundException('User not found'); return this.safePublicViewResolved(u);
  }
  /**
   * Viewer-aware profile view for GET /users/:id (leak fix, Part B).
   * 404 when the user does not exist. The caller themself gets the full
   * publicViewResolved (their own email/plan/role/privacy); ANY other
   * viewer gets ONLY the safe public view {id, displayName, bio,
   * avatarUrl} — never email, plan, role, banned, googleId, provider
   * or privacy. A missing/undefined viewer is treated as "other".
   */
  async getViewFor(id: string, viewerId: string | undefined): Promise<Omit<UserRecord, 'passwordHash'> | { id: string; displayName: string; bio?: string; avatarUrl?: string }> {
    const u = await this.repo.findById(id); if (!u) throw new NotFoundException('User not found');
    if (viewerId !== undefined && viewerId === id) return this.publicViewResolved(u);
    return this.safePublicViewResolved(u);
  }
  /**
   * Public user search for GET /users/search (Part B). An empty or
   * whitespace-only query returns [] without touching the repository
   * (the Pg search would otherwise match everything with `%%`).
   * Every result is mapped through safePublicViewResolved — email and
   * all other private fields are never returned.
   */
  async searchPublic(query: string): Promise<Array<{ id: string; displayName: string; bio?: string; avatarUrl?: string }>> {
    if (!query || !query.trim()) return [];
    const results = await this.repo.search(query);
    return Promise.all(results.map((u) => this.safePublicViewResolved(u)));
  }
  private async require(id: string): Promise<UserRecord> { const u = await this.repo.findById(id); if (!u) throw new NotFoundException('User not found'); return u; }
}
