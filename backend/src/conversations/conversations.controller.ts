import { Body, Controller, ForbiddenException, Get, Param, Patch, Post, UseGuards } from '@nestjs/common';
import { ConversationsService } from './conversations.service';
import { AddParticipantDto, CreateConversationDto, SetArchivedDto, SetDisappearingDto } from './dto';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard';
import { CurrentUser } from '../common/decorators/current-user.decorator';
@Controller('conversations') @UseGuards(JwtAuthGuard)
export class ConversationsController {
  constructor(private readonly convs: ConversationsService) {}
  @Post() create(@CurrentUser('sub') id: string, @Body() dto: CreateConversationDto) { return this.convs.create(id, dto.type, dto.participantIds, dto.title); }
  @Get() list(@CurrentUser('sub') id: string) { return this.convs.listForUser(id); }
  // NOTE: 'archived' MUST be declared before ':id' — otherwise Nest
  // captures 'archived' as a conversation id.
  @Get('archived') listArchived(@CurrentUser('sub') id: string) { return this.convs.listArchived(id); }
  @Get(':id') get(@Param('id') id: string) { return this.convs.get(id); }
  @Post(':id/participants') add(@Param('id') id: string, @Body() dto: AddParticipantDto) { return this.convs.addParticipant(id, dto.userId, (dto.role as 'member') || 'member'); }
  /** Archive / unarchive a conversation for the caller only. Any participant may archive for themselves. */
  @Patch(':id/archive') async setArchived(@Param('id') id: string, @CurrentUser('sub') userId: string, @Body() dto: SetArchivedDto) {
    return this.convs.setArchived(id, userId, dto.archived);
  }
  /** Set the disappearing-message timer (null = off). Any participant may set it. */
  @Patch(':id/disappearing') async setDisappearing(@Param('id') id: string, @CurrentUser('sub') userId: string, @Body() dto: SetDisappearingDto) {
    if (!(await this.convs.isParticipant(id, userId))) throw new ForbiddenException('Not a participant');
    return this.convs.setDisappearing(id, dto.seconds ?? null);
  }
}
