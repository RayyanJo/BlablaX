import { Body, Controller, Get, Param, Post, UseGuards } from '@nestjs/common';
import { ConversationsService } from './conversations.service';
import { AddParticipantDto, CreateConversationDto } from './dto';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard';
import { CurrentUser } from '../common/decorators/current-user.decorator';
@Controller('conversations') @UseGuards(JwtAuthGuard)
export class ConversationsController {
  constructor(private readonly convs: ConversationsService) {}
  @Post() create(@CurrentUser('sub') id: string, @Body() dto: CreateConversationDto) { return this.convs.create(id, dto.type, dto.participantIds, dto.title); }
  @Get() list(@CurrentUser('sub') id: string) { return this.convs.listForUser(id); }
  @Get(':id') get(@Param('id') id: string) { return this.convs.get(id); }
  @Post(':id/participants') add(@Param('id') id: string, @Body() dto: AddParticipantDto) { return this.convs.addParticipant(id, dto.userId, (dto.role as 'member') || 'member'); }
}
