import { Body, Controller, Delete, Get, Param, Patch, Post, Res, UseGuards } from '@nestjs/common';
import type { Response } from 'express';
import { ConversationsService } from './conversations.service';
import { AddParticipantDto, CreateConversationDto, CreateDmDto, SetArchivedDto, SetConversationAvatarDto, SetDisappearingDto, SetMutedDto, SetParticipantRoleDto } from './dto';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard';
import { CurrentUser } from '../common/decorators/current-user.decorator';
@Controller('conversations') @UseGuards(JwtAuthGuard)
export class ConversationsController {
  constructor(private readonly convs: ConversationsService) {}
  @Post() create(@CurrentUser('sub') id: string, @Body() dto: CreateConversationDto) { return this.convs.create(id, dto.type, dto.participantIds, dto.title); }
  /**
   * Create-or-get a 1:1 DM (QR add-friend flow). Idempotent: 200 with the
   * existing DM when one already exists, 201 when a new one is created.
   * 400 for a self-DM, 404 when the other user does not exist.
   */
  @Post('dm') async createDm(@CurrentUser('sub') id: string, @Body() dto: CreateDmDto, @Res() res: Response) {
    const { conversation, created } = await this.convs.getOrCreateDm(id, dto.userId);
    res.status(created ? 201 : 200).json(conversation);
  }
  @Get() list(@CurrentUser('sub') id: string) { return this.convs.listForUser(id); }
  // NOTE: 'archived' MUST be declared before ':id' — otherwise Nest
  // captures 'archived' as a conversation id.
  @Get('archived') listArchived(@CurrentUser('sub') id: string) { return this.convs.listArchived(id); }
  @Get(':id') get(@Param('id') id: string, @CurrentUser('sub') userId: string) { return this.convs.get(id, userId); }
  /**
   * Hard-delete a conversation (DELETE /conversations/:id). DM: either
   * participant deletes it for both. Group/channel: owner only
   * (members get 403 — use leave). Row + messages + memberships are
   * gone for everyone; see ConversationsService.deleteConversation.
   */
  @Delete(':id') deleteConversation(@Param('id') id: string, @CurrentUser('sub') userId: string) { return this.convs.deleteConversation(id, userId); }
  /** Mute / unmute a conversation for the caller only (notification silence, never hides it). */
  @Patch(':id/mute') async setMuted(@Param('id') id: string, @CurrentUser('sub') userId: string, @Body() dto: SetMutedDto) {
    return this.convs.setMuted(id, userId, dto.muted);
  }
  /** Mark a conversation read for the caller (watermark -> newest message, unreadCount becomes 0). */
  @Post(':id/read') async markRead(@Param('id') id: string, @CurrentUser('sub') userId: string) { return this.convs.markRead(id, userId); }
  /** Add a participant (owner/admin only; only the owner may grant 'admin'). */
  @Post(':id/participants') add(@Param('id') id: string, @CurrentUser('sub') userId: string, @Body() dto: AddParticipantDto) {
    return this.convs.addParticipant(userId, id, dto.userId, (dto.role as 'member') || 'member');
  }
  // NOTE: 'me' MUST be declared before ':userId' — otherwise Nest
  // captures 'me' as a user id. Same reason 'archived' precedes ':id'.
  /** Leave the conversation (the owner leaving transfers ownership). */
  @Delete(':id/participants/me') leave(@Param('id') id: string, @CurrentUser('sub') userId: string) { return this.convs.leaveConversation(id, userId); }
  /** Remove a participant (owner only; the owner cannot be removed). */
  @Delete(':id/participants/:userId') remove(@Param('id') id: string, @CurrentUser('sub') callerId: string, @Param('userId') userId: string) {
    return this.convs.removeParticipant(callerId, id, userId);
  }
  /** Change a participant's role (owner only, 'member' | 'admin'). */
  @Patch(':id/participants/:userId/role') setRole(@Param('id') id: string, @CurrentUser('sub') callerId: string, @Param('userId') userId: string, @Body() dto: SetParticipantRoleDto) {
    return this.convs.setParticipantRole(callerId, id, userId, dto.role as 'member' | 'admin');
  }
  /** Archive / unarchive a conversation for the caller only. Any participant may archive for themselves. */
  @Patch(':id/archive') async setArchived(@Param('id') id: string, @CurrentUser('sub') userId: string, @Body() dto: SetArchivedDto) {
    return this.convs.setArchived(id, userId, dto.archived);
  }
  /** Set the group picture from a ready media asset the caller owns (owner/admin only; members get 403). */
  @Post(':id/avatar') async setAvatar(@Param('id') id: string, @CurrentUser('sub') userId: string, @Body() dto: SetConversationAvatarDto) {
    return this.convs.setAvatar(id, userId, dto.mediaId);
  }
  /** Set the disappearing-message timer (null = off). Any participant may set it. */
  @Patch(':id/disappearing') async setDisappearing(@Param('id') id: string, @CurrentUser('sub') userId: string, @Body() dto: SetDisappearingDto) {
    // Reliability round, item 8c: resolve first — a malformed / missing
    // id 404s (and a non-participant 403s) instead of the old
    // participant-check-first order, which 403d a garbage id.
    await this.convs.get(id, userId);
    return this.convs.setDisappearing(id, dto.seconds ?? null);
  }
}
