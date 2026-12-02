import { Body, ConflictException, Controller, Get, Param, Post, Query, UseGuards } from '@nestjs/common';
import { IsEnum, IsOptional, IsString } from 'class-validator';
import { CallsService, CallType, LiveKitCallEndedError } from './calls.service';
import { ConversationsService } from '../conversations/conversations.service';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard';
import { CurrentUser } from '../common/decorators/current-user.decorator';

export class CreateCallDto {
  @IsString() conversation_id!: string;
  @IsEnum(['voice', 'video']) type!: CallType;
}

export class JoinCallDto {
  @IsOptional() @IsString() display_name?: string;
}

/**
 * Calls (API_SPEC §16). Signalling + call state only — media is
 * WebRTC via LiveKit and token issuance refuses with 503 while
 * LiveKit is unconfigured (see calls.service.ts). Joining an ended
 * call is 409; non-participants get 404 (call existence is not
 * leaked). Leaving as the last participant ends the call.
 */
@Controller('calls')
@UseGuards(JwtAuthGuard)
export class CallsController {
  constructor(
    private readonly calls: CallsService,
    private readonly convs: ConversationsService,
  ) {}

  private isParticipant = (conversationId: string, userId: string) =>
    this.convs.isParticipant(conversationId, userId);

  @Post()
  create(@CurrentUser('sub') userId: string, @Body() dto: CreateCallDto) {
    return this.calls.create(dto.conversation_id, userId, dto.type, this.isParticipant);
  }

  @Get()
  list(@CurrentUser('sub') userId: string, @Query('conversation_id') conversationId: string) {
    return this.calls.list(conversationId, userId, this.isParticipant);
  }

  @Get(':id')
  get(@CurrentUser('sub') userId: string, @Param('id') id: string) {
    return this.calls.get(id, userId, this.isParticipant);
  }

  @Post(':id/join')
  async join(
    @CurrentUser('sub') userId: string,
    @Param('id') id: string,
    @Body() dto: JoinCallDto,
  ) {
    try {
      const { call, token } = await this.calls.join(id, userId, dto.display_name, this.isParticipant);
      return { call_id: call.id, ...token, expires_in: token.expires_in };
    } catch (err) {
      if (err instanceof LiveKitCallEndedError) throw new ConflictException('Call has ended');
      throw err;
    }
  }

  @Post(':id/leave')
  leave(@CurrentUser('sub') userId: string, @Param('id') id: string) {
    return this.calls.leave(id, userId, this.isParticipant);
  }

  @Post(':id/end')
  end(@CurrentUser('sub') userId: string, @Param('id') id: string) {
    return this.calls.end(id, userId, this.isParticipant);
  }
}
