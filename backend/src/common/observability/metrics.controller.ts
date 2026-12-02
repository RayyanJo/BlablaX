import { Controller, Get, UseGuards } from '@nestjs/common';
import { MetricsService } from './metrics.service';
import { JwtAuthGuard } from '../guards/jwt-auth.guard';
import { RolesGuard } from '../guards/roles.guard';
import { Roles } from '../decorators/roles.decorator';

/**
 * GET /admin/metrics (Phase 9–10) — admin-only JSON counters (see
 * MetricsService). There is deliberately NO unauthenticated /metrics
 * endpoint: counters reveal traffic shape, so they stay behind the
 * admin role. A Prometheus scrape endpoint is a follow-up, not this.
 */
@Controller('admin/metrics')
@UseGuards(JwtAuthGuard, RolesGuard)
@Roles('admin')
export class MetricsController {
  constructor(private readonly metrics: MetricsService) {}

  @Get()
  getMetrics() {
    return { ...this.metrics.snapshot(), storage: 'in-process counters (reset on restart — not billing data)' };
  }
}
