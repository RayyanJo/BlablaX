/**
 * BlablaX — Agent Council HTTP API.
 *
 * All routes are JWT-authenticated and owner-scoped: another user gets
 * 404, never the council. The user is the moderator — only the owner
 * can create, start, pause, resume, stop, message, reorder, skip, or
 * decide proposals. Agents have no endpoint here at all.
 *
 *   POST   /ai/councils                                    create (default 3-item agenda)
 *   GET    /ai/councils                                    list mine
 *   GET    /ai/councils/:id                                messages + proposals + agenda
 *   POST   /ai/councils/:id/start                          run the debate (agenda items in sequence)
 *   POST   /ai/councils/:id/message                        moderator message
 *   POST   /ai/councils/:id/pause | resume | stop          moderator controls
 *   POST   /ai/councils/:id/agenda/reorder                 prioritise pending items
 *   POST   /ai/councils/:id/agenda/:itemId/skip            skip a pending item
 *   POST   /ai/councils/:id/proposals                      record a proposal
 *   POST   /ai/councils/:id/proposals/:proposalId/approve  needs the single-use approval id (15 min)
 *   POST   /ai/councils/:id/proposals/:proposalId/reject
 *   GET    /ai/councils/:id/audit
 *
 * No provider key configured → 502 with the real reason, never a
 * fake agent reply. Council rooms are NOT end-to-end encrypted.
 */
import { Body, Controller, Get, HttpException, HttpStatus, Param, Post, UseGuards } from '@nestjs/common';
import { IsArray, IsInt, IsOptional, IsString, Max, MaxLength, Min, MinLength } from 'class-validator';
import { CouncilService, CouncilNotFoundError, CouncilForbiddenError } from './council.service';
import { JwtAuthGuard } from '../../common/guards/jwt-auth.guard';
import { CurrentUser } from '../../common/decorators/current-user.decorator';

export class CreateCouncilDto {
  @IsString() @MinLength(1) @MaxLength(500) topic!: string;
  @IsOptional() @IsArray() participants?: Array<{
    agentId: string;
    displayName: string;
    role: 'arabic' | 'reasoning' | 'coding' | 'summariser';
    modelId: string;
    provider: string;
  }>;
  @IsOptional() @IsArray() agenda?: Array<{ title: string; target: string; description?: string }>;
  @IsOptional() @IsInt() @Min(1) @Max(20) maxTurnsPerItem?: number;
}

export class ModeratorMessageDto {
  @IsString() @MinLength(1) @MaxLength(5000) content!: string;
}

export class ReorderAgendaDto {
  @IsArray() @IsString({ each: true }) orderedIds!: string[];
}

export class SubmitProposalDto {
  @IsString() agendaItemId!: string;
  @IsOptional() @IsString() agentId?: string | null;
  @IsString() @MinLength(1) title!: string;
  @IsString() target!: string;
  @IsString() @MinLength(1) change!: string;
  @IsOptional() @IsString() patch?: string;
  @IsOptional() @IsString() risks?: string;
}

export class ApproveProposalDto {
  @IsString() @MinLength(1) approvalId!: string;
}

@Controller('ai/councils')
@UseGuards(JwtAuthGuard)
export class CouncilController {
  constructor(private readonly councils: CouncilService) {}

  @Post()
  create(@CurrentUser('sub') ownerId: string, @Body() dto: CreateCouncilDto) {
    try {
      return this.councils.createCouncil({ ...dto, ownerId });
    } catch (err) {
      throw this.mapError(err);
    }
  }

  @Get()
  list(@CurrentUser('sub') ownerId: string) {
    return this.councils.listCouncils(ownerId);
  }

  @Get(':id')
  get(@Param('id') id: string, @CurrentUser('sub') ownerId: string) {
    try {
      return this.councils.getCouncil(ownerId, id);
    } catch (err) {
      throw this.mapError(err);
    }
  }

  @Post(':id/start')
  async start(@Param('id') id: string, @CurrentUser('sub') ownerId: string) {
    try {
      return await this.councils.start(ownerId, id);
    } catch (err) {
      throw this.mapError(err);
    }
  }

  @Post(':id/message')
  message(@Param('id') id: string, @CurrentUser('sub') ownerId: string, @Body() dto: ModeratorMessageDto) {
    try {
      return this.councils.moderatorMessage(ownerId, id, dto.content);
    } catch (err) {
      throw this.mapError(err);
    }
  }

  @Post(':id/pause')
  pause(@Param('id') id: string, @CurrentUser('sub') ownerId: string) {
    try {
      return this.councils.pause(ownerId, id);
    } catch (err) {
      throw this.mapError(err);
    }
  }

  @Post(':id/resume')
  resume(@Param('id') id: string, @CurrentUser('sub') ownerId: string) {
    try {
      return this.councils.resume(ownerId, id);
    } catch (err) {
      throw this.mapError(err);
    }
  }

  @Post(':id/stop')
  stop(@Param('id') id: string, @CurrentUser('sub') ownerId: string) {
    try {
      return this.councils.stop(ownerId, id);
    } catch (err) {
      throw this.mapError(err);
    }
  }

  @Post(':id/agenda/reorder')
  reorder(@Param('id') id: string, @CurrentUser('sub') ownerId: string, @Body() dto: ReorderAgendaDto) {
    try {
      return this.councils.reorderAgenda(ownerId, id, dto.orderedIds);
    } catch (err) {
      throw this.mapError(err);
    }
  }

  @Post(':id/agenda/:itemId/skip')
  skip(@Param('id') id: string, @Param('itemId') itemId: string, @CurrentUser('sub') ownerId: string) {
    try {
      return this.councils.skipAgendaItem(ownerId, id, itemId);
    } catch (err) {
      throw this.mapError(err);
    }
  }

  @Post(':id/proposals')
  submitProposal(@Param('id') id: string, @CurrentUser('sub') ownerId: string, @Body() dto: SubmitProposalDto) {
    try {
      return this.councils.submitProposal(ownerId, id, {
        agendaItemId: dto.agendaItemId,
        agentId: dto.agentId ?? null,
        title: dto.title,
        target: dto.target,
        change: dto.change,
        patch: dto.patch ?? '',
        risks: dto.risks ?? '',
      });
    } catch (err) {
      throw this.mapError(err);
    }
  }

  @Post(':id/proposals/:proposalId/approve')
  approve(
    @Param('id') id: string,
    @Param('proposalId') proposalId: string,
    @CurrentUser('sub') ownerId: string,
    @Body() dto: ApproveProposalDto,
  ) {
    try {
      return this.councils.approveProposal(ownerId, id, proposalId, dto.approvalId);
    } catch (err) {
      throw this.mapError(err);
    }
  }

  @Post(':id/proposals/:proposalId/reject')
  reject(@Param('id') id: string, @Param('proposalId') proposalId: string, @CurrentUser('sub') ownerId: string) {
    try {
      return this.councils.rejectProposal(ownerId, id, proposalId);
    } catch (err) {
      throw this.mapError(err);
    }
  }

  @Get(':id/audit')
  audit(@Param('id') id: string, @CurrentUser('sub') ownerId: string) {
    try {
      return this.councils.getAuditLog(ownerId, id);
    } catch (err) {
      throw this.mapError(err);
    }
  }

  private mapError(err: unknown): HttpException {
    if (err instanceof CouncilNotFoundError) return new HttpException(err.message, HttpStatus.NOT_FOUND);
    if (err instanceof CouncilForbiddenError) return new HttpException(err.message, HttpStatus.NOT_FOUND);
    if (err instanceof Error) {
      const msg = err.message;
      if (/gateway is not wired|not configured/i.test(msg)) {
        return new HttpException(msg, HttpStatus.BAD_GATEWAY);
      }
      if (/already|expired|does not match|Cannot|needs|must be|not a known|not in the council/i.test(msg)) {
        return new HttpException(msg, HttpStatus.BAD_REQUEST);
      }
      return new HttpException(msg, HttpStatus.BAD_REQUEST);
    }
    return new HttpException('Council error.', HttpStatus.BAD_REQUEST);
  }
}
