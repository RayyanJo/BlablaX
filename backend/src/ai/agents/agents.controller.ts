/**
 * BlablaX — Agent CRUD + execution HTTP API (Phase 5–8).
 *
 * All routes are JWT-authenticated and owner-scoped: an agent is only
 * visible to its owner (other users get 404, never a leak). Agents are
 * stored in the in-memory AgentStore until the Postgres `agents` table
 * lands (see agent.service.ts) — data is lost on restart.
 *
 * Execution (`POST /ai/agents/:id/run`) runs the agent runtime:
 * scope/E2EE checks first, one gateway chat call, then at most one tool
 * call. Sensitive tools require a human approval: the run returns
 * `approval_required` with an `approvalId`, and the caller resumes with
 * POST `/ai/agents/:id/approvals/:approvalId/approve` (or denies with
 * `/deny`). Approvals are single-use and expire after 15 minutes.
 * No tool executor fakes a result — an unwired tool refuses clearly.
 *
 * Route prefix is `ai/agents` (not bare `agents`): the app calls
 * `/ai/agents*` (see ai_repository.dart) and the council lives under
 * `ai/councils`, so the agents API lives under `ai/` too.
 * Renamed 2026-12-08 (Round 1): the bare `/agents` prefix 404'd live.
 */
import { Body, Controller, Delete, Get, Param, Patch, Post, UseGuards } from '@nestjs/common';
import { AgentService } from './agent.service';
import { AgentRuntimeService } from './agent-runtime.service';
import { CreateAgentDto, RunAgentDto, UpdateAgentDto } from './dto';
import { JwtAuthGuard } from '../../common/guards/jwt-auth.guard';
import { CurrentUser } from '../../common/decorators/current-user.decorator';
import { PlanService } from '../../subscriptions/plan.service';

@Controller('ai/agents')
@UseGuards(JwtAuthGuard)
export class AgentsController {
  constructor(
    private readonly agents: AgentService,
    private readonly runtime: AgentRuntimeService,
    private readonly plans: PlanService,
  ) {}

  @Post()
  create(@CurrentUser('sub') ownerId: string, @Body() dto: CreateAgentDto) {
    return this.agents.createAgent({ ...dto, ownerId });
  }

  @Get()
  list(@CurrentUser('sub') ownerId: string) {
    return this.agents.listAgents(ownerId);
  }

  @Get(':id')
  get(@Param('id') id: string, @CurrentUser('sub') ownerId: string) {
    return this.agents.getAgent(id, ownerId);
  }

  @Patch(':id')
  update(@Param('id') id: string, @CurrentUser('sub') ownerId: string, @Body() dto: UpdateAgentDto) {
    return this.agents.updateAgent(id, ownerId, dto);
  }

  @Post(':id/enable')
  enable(@Param('id') id: string, @CurrentUser('sub') ownerId: string) {
    return this.agents.setEnabled(id, ownerId, true);
  }

  @Post(':id/disable')
  disable(@Param('id') id: string, @CurrentUser('sub') ownerId: string) {
    return this.agents.setEnabled(id, ownerId, false);
  }

  @Delete(':id')
  async remove(@Param('id') id: string, @CurrentUser('sub') ownerId: string) {
    await this.agents.deleteAgent(id, ownerId);
    return { deleted: true, id };
  }

  @Post(':id/run')
  async run(@Param('id') id: string, @CurrentUser('sub') ownerId: string, @Body() dto: RunAgentDto) {
    const agent = await this.agents.getAgent(id, ownerId);
    const plan = await this.plans.getPlanForUser(ownerId);
    return this.runtime.runAgent({
      agent,
      ownerId,
      conversationId: dto.conversationId,
      isE2eeConversation: dto.isE2eeConversation,
      aiAccessAuthorized: dto.aiAccessAuthorized,
      userMessage: dto.userMessage,
      untrustedContext: dto.untrustedContext,
      plan,
    });
  }

  @Post(':id/approvals/:approvalId/approve')
  async approve(@Param('id') id: string, @Param('approvalId') approvalId: string, @CurrentUser('sub') ownerId: string) {
    const agent = await this.agents.getAgent(id, ownerId);
    return this.runtime.resumeRun(approvalId, agent);
  }

  @Post(':id/approvals/:approvalId/deny')
  async deny(@Param('id') id: string, @Param('approvalId') approvalId: string, @CurrentUser('sub') ownerId: string) {
    const agent = await this.agents.getAgent(id, ownerId);
    await this.runtime.denyRun(approvalId, agent);
    return { denied: true, approvalId };
  }

  @Get(':id/audit')
  async audit(@Param('id') id: string, @CurrentUser('sub') ownerId: string) {
    await this.agents.getAgent(id, ownerId);
    return this.runtime.getAuditLog(id);
  }
}
