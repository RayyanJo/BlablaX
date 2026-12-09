import { Body, Controller, Delete, Get, Inject, NotFoundException, Param, Patch, Post, Query, UseGuards } from '@nestjs/common';
import { UsersService } from './users.service';
import { BlockDto, SetAvatarDto, UpdatePrivacyDto, UpdateProfileDto } from './dto';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard';
import { CurrentUser } from '../common/decorators/current-user.decorator';
import { PRESENCE_STORE } from '../database/repositories';
import type { PresenceStore } from '../database/presence-store';
/** Strict UUID check (v1–v5 shape) — guards GET /users/:id against Pg 500s on garbage ids. */
const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
@Controller('users')
@UseGuards(JwtAuthGuard)
export class UsersController {
  constructor(private readonly users: UsersService, @Inject(PRESENCE_STORE) private readonly presence: PresenceStore) {}
  @Get('me') async me(@CurrentUser('sub') id: string) { const u = await this.users.findById(id); return u ? this.users.publicViewResolved(u) : { error: 'not found' }; }
  @Patch('me') async updateMe(@CurrentUser('sub') id: string, @Body() dto: UpdateProfileDto) { return this.users.publicViewResolved(await this.users.updateProfile(id, dto)); }
  /**
   * Set the caller's avatar from a ready media asset they own
   * (POST /media/presign -> PUT -> POST /media/:id/complete first).
   * The stored reference is resolved to a fresh presigned GET URL in
   * the response. PATCH /users/me {avatarUrl} keeps working for plain
   * https URLs.
   */
  @Post('me/avatar') async setAvatar(@CurrentUser('sub') id: string, @Body() dto: SetAvatarDto) {
    return this.users.publicViewResolved(await this.users.setAvatar(id, dto.mediaId));
  }
  @Patch('me/privacy') async privacy(@CurrentUser('sub') id: string, @Body() dto: UpdatePrivacyDto) { return this.users.updatePrivacy(id, dto); }
  /**
   * Presence for any user (any authenticated user may query it):
   * {userId, online, lastSeenAt} — lastSeenAt is null while the user is
   * online and null when the user has never been seen online.
   */
  @Get(':id/presence') async presenceFor(@Param('id') id: string) {
    // Presence must never 500: while Redis is down the store degrades
    // to offline/unknown, and this catch is the last line of defence
    // (e.g. a store implementation that still throws).
    try {
      const online = await this.presence.isOnline(id);
      const lastSeen = online ? null : await this.presence.lastSeenAt(id);
      return { userId: id, online, lastSeenAt: lastSeen ? lastSeen.toISOString() : null };
    } catch {
      return { userId: id, online: false, lastSeenAt: null };
    }
  }
  @Get(':id/public') async publicProfile(@Param('id') id: string) { return this.users.getPublicProfile(id); }
  /**
   * Public user search — MUST be declared before `@Get(':id')`: Nest
   * matches routes in declaration order, and without this `search`
   * would fall through to `:id` with id='search' (Pg then 500s with
   * "invalid input syntax for type uuid"). Empty/missing q returns [].
   */
  @Get('search') async search(@Query('q') q?: string) { return this.users.searchPublic(q ?? ''); }
  /**
   * Users the caller blocked (blocked-users screen), newest first.
   * Declared before `@Get(':id')` for the same reason as 'search':
   * otherwise 'blocked' would be captured as a user id.
   */
  @Get('blocked') async listBlocked(@CurrentUser('sub') id: string) { return this.users.listBlocked(id); }
  @Get(':id') async get(@Param('id') id: string, @CurrentUser('sub') callerId: string) {
    // A non-UUID id can never be a user: 404 here instead of letting
    // Pg throw a 500 ("invalid input syntax for type uuid").
    if (!UUID_RE.test(id)) throw new NotFoundException('User not found');
    return this.users.getViewFor(id, callerId);
  }
  @Post('block') block(@CurrentUser('sub') id: string, @Body() dto: BlockDto) { return this.users.block(id, dto.targetUserId, dto.reason); }
  /**
   * Unblock a user (DELETE /users/block/:userId). Idempotent:
   * `{unblocked: false}` when there was no block. A malformed id
   * 404s instead of letting Pg throw a 500 on the uuid column.
   */
  @Delete('block/:userId') unblock(@CurrentUser('sub') id: string, @Param('userId') targetId: string) {
    if (!UUID_RE.test(targetId)) throw new NotFoundException('User not found');
    return this.users.unblock(id, targetId);
  }
  @Post('report') report(@CurrentUser('sub') id: string, @Body() dto: BlockDto) { return this.users.report(id, dto.targetUserId, dto.reason || 'reported'); }
}
