import { Controller, Get, Query, UseGuards } from '@nestjs/common';
import { MessagesService } from './messages.service';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard';
import { CurrentUser } from '../common/decorators/current-user.decorator';

/**
 * Starred messages — `GET /starred`.
 *
 * The caller's starred messages, newest starred first. Only non-deleted
 * messages are ever returned (a silently-deleted message loses its
 * stars on delete and is filtered out of the list). `q` filters by
 * message content (case-insensitive; Arabic hamza/alef-normalised).
 *
 * Response: `{items: [{id, conversationId, conversationTitle?,
 * senderId, senderDisplayName?, type, content, createdAt, starredAt}],
 * total}` — `total` counts all matching stars before limit/offset.
 */
@Controller('starred')
@UseGuards(JwtAuthGuard)
export class StarredController {
  constructor(private readonly msgs: MessagesService) {}

  @Get()
  async list(
    @CurrentUser('sub') userId: string,
    @Query('limit') limit?: string,
    @Query('offset') offset?: string,
    @Query('q') q?: string,
  ) {
    return this.msgs.listStarred(userId, {
      limit: limit ? parseInt(limit, 10) : 50,
      offset: offset ? parseInt(offset, 10) : 0,
      q: q || undefined,
    });
  }
}
