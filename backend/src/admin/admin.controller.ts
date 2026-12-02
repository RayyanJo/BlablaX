import { Body, Controller, Get, Inject, Optional, Param, Post, Query, UseGuards } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import type { Pool } from 'pg';
import type Redis from 'ioredis';
import { UsersService } from '../users/users.service';
import { AiGatewayService } from '../ai/ai-gateway.service';
import { UsageService } from '../ai/usage.service';
import { AgentRuntimeService } from '../ai/agents/agent-runtime.service';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard';
import { RolesGuard } from '../common/guards/roles.guard';
import { Roles } from '../common/decorators/roles.decorator';
import { CurrentUser } from '../common/decorators/current-user.decorator';
import { AdminAuditService } from './audit.service';
import { SecurityAuditService } from '../common/security/security-audit.service';
import { SecurityModule } from '../common/security/security.module';
import { PG_POOL, REDIS_CLIENT } from '../database/database.module';

/**
 * Admin dashboard backend (Phase 5–8). All routes require JWT auth +
 * role `admin` or `moderator` (RolesGuard; non-admin callers get 403).
 *
 * - GET  /admin/users[?q=]        user list / search (email, displayName)
 * - POST /admin/users/:id/ban     ban a user (audited)
 * - POST /admin/users/:id/unban   unban a user (audited)
 * - POST /admin/users/:id/plan    set subscription plan (audited)
 * - GET  /admin/reports           abuse reports
 * - POST /admin/reports/:id/resolve  mark a report reviewed/actioned (audited)
 * - GET  /admin/ai/providers      provider health/config
 * - GET  /admin/ai/usage          AI usage totals (all users, this month)
 * - GET  /admin/stats             dashboard counters
 * - GET  /admin/health            system health (live db/redis checks, same rules as /health)
 * - GET  /admin/audit-log         audit entries: admin actions + agent runtime
 *                                 (IN-MEMORY store — see audit.service.ts; not
 *                                 a durable compliance record until the
 *                                 audit_logs migration lands)
 */
@Controller('admin') @UseGuards(JwtAuthGuard, RolesGuard) @Roles('admin', 'moderator')
export class AdminController {
  constructor(
    private readonly users: UsersService,
    private readonly ai: AiGatewayService,
    private readonly usageService: UsageService,
    private readonly agentRuntime: AgentRuntimeService,
    private readonly audit: AdminAuditService,
    private readonly securityAudit: SecurityAuditService,
    private readonly config: ConfigService,
    @Inject(PG_POOL) private readonly pool: Pool,
    @Optional() @Inject(REDIS_CLIENT) private readonly redis: Redis | null,
  ) {}
  @Get('users') async listUsers(@Query('q') q?: string) {
    const users = q ? await this.users.search(q) : await this.users.list();
    return users.map((u) => this.users.publicView(u));
  }
  @Post('users/:id/ban') async ban(@Param('id') id: string, @CurrentUser('sub') actor: string) {
    const user = this.users.publicView(await this.users.setBanned(id, true));
    this.audit.append(actor, 'user.ban', id);
    return user;
  }
  @Post('users/:id/unban') async unban(@Param('id') id: string, @CurrentUser('sub') actor: string) {
    const user = this.users.publicView(await this.users.setBanned(id, false));
    this.audit.append(actor, 'user.unban', id);
    return user;
  }
  @Post('users/:id/plan') async setPlan(@Param('id') id: string, @CurrentUser('sub') actor: string, @Body() body: { plan: string }) {
    const user = this.users.publicView(await this.users.setPlan(id, body.plan));
    this.audit.append(actor, 'user.set_plan', id, { plan: body.plan });
    return user;
  }
  @Get('reports') reports() { return this.users.listReports(); }
  @Post('reports/:id/resolve') async resolveReport(@Param('id') id: string, @CurrentUser('sub') actor: string, @Body() body: { status?: string }) {
    const status = body.status === 'actioned' ? 'actioned' : 'reviewed';
    const report = await this.users.resolveReport(id, status);
    this.audit.append(actor, 'report.resolve', id, { status });
    return report;
  }
  @Get('ai/providers') providers() { return this.ai.providers(); }
  @Get('ai/usage') async usage() { const total = await this.usageService.getTotalUsageThisMonth(); return { usedTokensThisMonth: total.totalTokens, estimatedCostUsd: total.estimatedCostUsd, requestCount: total.requestCount, entries: await this.usageService.listUsage() }; }
  @Get('stats') async stats() { const total = await this.usageService.getTotalUsageThisMonth(); const users = await this.users.list(); const reports = await this.users.listReports(); return { users: users.length, openReports: reports.filter((r) => r.status === 'open').length, aiTokensThisMonth: total.totalTokens }; }
  @Get('health') async health() {
    // Same honesty rules as GET /health: db 'ok' only on a real SELECT 1,
    // redis 'ok' only on a real PONG.
    let db = 'unreachable';
    if (this.config.get<string>('databaseUrl')) {
      try { await this.pool.query('SELECT 1'); db = 'ok'; } catch { db = 'unreachable'; }
    }
    let redis = 'not_configured';
    if (this.redis) {
      try { redis = (await this.redis.ping()) === 'PONG' ? 'ok' : 'unreachable'; } catch { redis = 'unreachable'; }
    }
    return { status: 'ok', db, redis, timestamp: new Date().toISOString() };
  }
  @Get('audit-log') async auditLog(@Query('limit') limit?: string) {
    const n = limit ? parseInt(limit, 10) : 100;
    const [adminEntries, agentEntries] = await Promise.all([
      this.audit.list(n),
      this.agentRuntime.getAllAuditLog(n),
    ]);
    const securityEntries = this.securityAudit.list(n);
    const merged = [
      ...adminEntries.map((e) => ({ ...e, source: 'admin' as const })),
      ...agentEntries.map((e) => ({ ...e, source: 'agent_runtime' as const })),
      ...securityEntries.map((e) => ({ ...e, source: 'security' as const })),
    ].sort((a, b) => new Date(b.createdAt).getTime() - new Date(a.createdAt).getTime());
    return { entries: merged.slice(0, n), storage: 'in-memory (not durable — see audit.service.ts)' };
  }
}
