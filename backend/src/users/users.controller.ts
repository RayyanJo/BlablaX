import { Body, Controller, Get, Inject, Param, Patch, Post, UseGuards } from '@nestjs/common';
import { UsersService } from './users.service';
import { BlockDto, UpdatePrivacyDto, UpdateProfileDto } from './dto';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard';
import { CurrentUser } from '../common/decorators/current-user.decorator';
import { PRESENCE_STORE } from '../database/repositories';
import type { PresenceStore } from '../database/presence-store';
@Controller('users')
@UseGuards(JwtAuthGuard)
export class UsersController {
  constructor(private readonly users: UsersService, @Inject(PRESENCE_STORE) private readonly presence: PresenceStore) {}
  @Get('me') async me(@CurrentUser('sub') id: string) { const u = await this.users.findById(id); return u ? this.users.publicView(u) : { error: 'not found' }; }
  @Patch('me') async updateMe(@CurrentUser('sub') id: string, @Body() dto: UpdateProfileDto) { return this.users.publicView(await this.users.updateProfile(id, dto)); }
  @Patch('me/privacy') async privacy(@CurrentUser('sub') id: string, @Body() dto: UpdatePrivacyDto) { return this.users.updatePrivacy(id, dto); }
  /**
   * Presence for any user (any authenticated user may query it):
   * {userId, online, lastSeenAt} — lastSeenAt is null while the user is
   * online and null when the user has never been seen online.
   */
  @Get(':id/presence') async presenceFor(@Param('id') id: string) {
    const online = await this.presence.isOnline(id);
    const lastSeen = online ? null : await this.presence.lastSeenAt(id);
    return { userId: id, online, lastSeenAt: lastSeen ? lastSeen.toISOString() : null };
  }
  @Get(':id/public') async publicProfile(@Param('id') id: string) { return this.users.getPublicProfile(id); }
  @Get(':id') async get(@Param('id') id: string) { const u = await this.users.findById(id); return u ? this.users.publicView(u) : { error: 'not found' }; }
  @Post('block') block(@CurrentUser('sub') id: string, @Body() dto: BlockDto) { return this.users.block(id, dto.targetUserId, dto.reason); }
  @Post('report') report(@CurrentUser('sub') id: string, @Body() dto: BlockDto) { return this.users.report(id, dto.targetUserId, dto.reason || 'reported'); }
}
