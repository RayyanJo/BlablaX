import { Inject, Injectable, BadRequestException, NotFoundException } from '@nestjs/common';
import { USER_REPOSITORY, UserRepository } from '../database/repositories';
import { isPlanName } from '../subscriptions/plans';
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
  constructor(@Inject(USER_REPOSITORY) private readonly repo: UserRepository) {}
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
  async report(reporterId: string, targetUserId: string, reason: string): Promise<ReportRecord> {
    await this.require(reporterId); await this.require(targetUserId);
    return this.repo.report(reporterId, targetUserId, reason);
  }
  listReports(): Promise<ReportRecord[]> { return this.repo.listReports(); }
  async resolveReport(id: string, status: 'reviewed' | 'actioned'): Promise<ReportRecord> {
    const r = await this.repo.resolveReport(id, status); if (!r) throw new NotFoundException('Report not found'); return r;
  }
  publicView(u: UserRecord) { const { passwordHash: _h, ...rest } = u; return rest; }
  /**
   * The QR-safe public profile: ONLY id, displayName, bio, avatarUrl —
   * NEVER email, phone, role, plan or any other private field. bio /
   * avatarUrl are omitted entirely when the record has none (the app's
   * QR scan shows just a name + optional bio/avatar). Used by
   * GET /users/:id/public.
   */
  safePublicView(u: UserRecord): { id: string; displayName: string; bio?: string; avatarUrl?: string } {
    const out: { id: string; displayName: string; bio?: string; avatarUrl?: string } = { id: u.id, displayName: u.displayName };
    if (u.bio !== undefined) out.bio = u.bio;
    if (u.avatarUrl !== undefined) out.avatarUrl = u.avatarUrl;
    return out;
  }
  /** Public profile for any user (QR scan / add-friend): 404 when unknown. */
  async getPublicProfile(id: string): Promise<{ id: string; displayName: string; bio?: string; avatarUrl?: string }> {
    const u = await this.repo.findById(id); if (!u) throw new NotFoundException('User not found'); return this.safePublicView(u);
  }
  private async require(id: string): Promise<UserRecord> { const u = await this.repo.findById(id); if (!u) throw new NotFoundException('User not found'); return u; }
}
