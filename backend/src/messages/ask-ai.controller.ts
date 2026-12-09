/**
 * BlablaX — private @AI Q&A (fix round, 2026-12-09).
 *
 *   POST /conversations/:id/ask-ai
 *   body     { "prompt": string, "model"?: string }
 *   response { "reply": string, "citations": [{ "messageId": string, "content"?: string }], "model": string }
 *   ("model" is the id that actually served the answer — the failover
 *   model when the requested one could not serve, never the requested
 *   id when something else answered.)
 *
 * In a group, an @AI question + answer posted as messages is visible
 * to the whole group. This endpoint is the private alternative: the
 * asker gets the same answer (same generation path as the @AI mention
 * reply) and only the asker ever sees it — NO messages are persisted.
 *
 * Participant-only (404 unknown conversation, 403 non-member, via
 * MessagesService.askAi). A mention refusal (unknown model, E2EE,
 * spent daily quota, provider failure) surfaces as a 400 carrying the
 * honest note, never a fake reply.
 *
 * Lives in MessagesModule, not ConversationsModule: it needs
 * MessagesService, and ConversationsModule does not import
 * MessagesModule (importing it there would be a module cycle). A
 * second controller class on the same 'conversations' prefix, next to
 * MessagesController's 'conversations/:conversationId/messages'
 * routes — the ':id/ask-ai' route does not collide with any of them.
 */
import { Body, Controller, HttpException, HttpStatus, Param, Post, UseGuards } from '@nestjs/common';
import { MessagesService } from './messages.service';
import { AskAiDto } from './dto';
import { MentionRefusalError } from '../ai/mention.service';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard';
import { CurrentUser } from '../common/decorators/current-user.decorator';

@Controller('conversations')
@UseGuards(JwtAuthGuard)
export class AskAiController {
  constructor(private readonly msgs: MessagesService) {}

  @Post(':id/ask-ai')
  async askAi(@Param('id') id: string, @CurrentUser('sub') userId: string, @Body() dto: AskAiDto) {
    try {
      return await this.msgs.askAi(userId, id, dto.prompt, dto.model);
    } catch (err) {
      throw this.mapError(err);
    }
  }

  private mapError(err: unknown): HttpException {
    // Nest's own HTTP exceptions (400 empty prompt, 403 non-member,
    // 404 unknown conversation) pass through unchanged.
    if (err instanceof HttpException) return err;
    // A mention refusal (unknown model, E2EE, spent quota, provider
    // failure) is a client-visible 400 carrying the honest note.
    if (err instanceof MentionRefusalError) return new HttpException(err.note, HttpStatus.BAD_REQUEST);
    if (err instanceof Error) return new HttpException(err.message, HttpStatus.BAD_GATEWAY);
    return new HttpException(
      'The AI assistant could not reply right now. Please try again later.',
      HttpStatus.BAD_GATEWAY,
    );
  }
}
