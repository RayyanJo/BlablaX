import { Body, Controller, Delete, Get, Param, Patch, Post, Query, UseGuards } from '@nestjs/common';
import { MessagesService } from './messages.service';
import { EditMessageDto, SendMessageDto, ToggleReactionDto } from './dto';
import { ConversationsService } from '../conversations/conversations.service';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard';
import { CurrentUser } from '../common/decorators/current-user.decorator';
import { ForbiddenException } from '@nestjs/common';
@Controller('conversations/:conversationId/messages') @UseGuards(JwtAuthGuard)
export class MessagesController {
  constructor(private readonly msgs: MessagesService, private readonly convs: ConversationsService) {}
  private async assertMember(convId: string, userId: string) { if (!(await this.convs.isParticipant(convId, userId))) throw new ForbiddenException('Not a participant'); }
  @Post() async send(@Param('conversationId') c: string, @CurrentUser('sub') u: string, @Body() dto: SendMessageDto) {
    await this.assertMember(c, u);
    const conv = await this.convs.get(c);
    return this.msgs.send(c, u, dto.type, dto.content, dto.mediaId, dto.replyToId, conv.participants.map((p) => p.userId));
  }
  @Get() async list(@Param('conversationId') c: string, @CurrentUser('sub') u: string, @Query('limit') limit?: string, @Query('before') before?: string) { await this.assertMember(c, u); return this.msgs.list(c, limit ? parseInt(limit, 10) : 50, u, before); }
  @Patch(':id') edit(@Param('id') id: string, @CurrentUser('sub') u: string, @Body() dto: EditMessageDto) { return this.msgs.edit(id, u, dto.content); }
  @Delete(':id') remove(@Param('id') id: string, @CurrentUser('sub') u: string) { return this.msgs.delete(id, u); }
  @Post(':id/read') read(@Param('id') id: string, @CurrentUser('sub') u: string) { return this.msgs.markRead(id, u); }
  @Post(':id/delivered') delivered(@Param('id') id: string, @CurrentUser('sub') u: string) { return this.msgs.markDelivered(id, u); }
  /** Per-participant delivery/read status for a message (participant-only). */
  @Get(':id/receipts') receipts(@Param('id') id: string, @CurrentUser('sub') u: string) { return this.msgs.getReceipts(id, u); }
  /** Toggle an emoji reaction on a message (participant-only). Returns {messageId, reactions} with reactedByMe for the caller. */
  @Post(':messageId/reactions') async react(@Param('conversationId') c: string, @Param('messageId') messageId: string, @CurrentUser('sub') u: string, @Body() dto: ToggleReactionDto) {
    await this.assertMember(c, u);
    const reactions = await this.msgs.toggleReaction(messageId, c, u, dto.emoji);
    return { messageId, reactions };
  }
  /** Toggle the caller's star on a message (participant-only). Returns {starred, messageId}. */
  @Post(':messageId/star') async star(@Param('conversationId') c: string, @Param('messageId') messageId: string, @CurrentUser('sub') u: string) {
    await this.assertMember(c, u);
    return this.msgs.toggleStar(messageId, c, u);
  }
}
