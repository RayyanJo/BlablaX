/**
 * BlablaX — Observability: in-process metrics counters (Phase 9–10).
 *
 * Plain counters, no external dependency, no Prometheus exposition
 * format (that is a follow-up: a /metrics Prometheus scrape endpoint
 * would need a client library and a cardinality policy). The admin
 * endpoint GET /admin/metrics returns these counters as JSON.
 *
 * Counters are process-local and reset on restart — they are
 * operational telemetry, not billing data (billing stays in
 * UsageService / ai_usage). Wiring:
 *   - requestsTotal / requestsByStatus / errorsTotal: LoggingInterceptor
 *     (every HTTP request that reaches a controller).
 *   - messagesSent: MessagesService.send.
 *   - aiCalls: UsageService.recordUsage (one record per completed
 *     provider call, streaming included).
 * All increments are best-effort: a metrics failure must never fail
 * the request it measures, so increment methods never throw.
 */
import { Injectable } from '@nestjs/common';

export interface MetricsSnapshot {
  startedAt: string;
  uptimeSeconds: number;
  requestsTotal: number;
  requestsByStatus: Record<string, number>;
  errorsTotal: number;
  messagesSent: number;
  aiCalls: number;
}

@Injectable()
export class MetricsService {
  private readonly startedAt = new Date();
  private requestsTotal = 0;
  private readonly requestsByStatus = new Map<number, number>();
  private errorsTotal = 0;
  private messagesSent = 0;
  private aiCalls = 0;

  recordRequest(status: number): void {
    try {
      this.requestsTotal += 1;
      this.requestsByStatus.set(status, (this.requestsByStatus.get(status) || 0) + 1);
      if (status >= 400) this.errorsTotal += 1;
    } catch {
      /* metrics must never break a request */
    }
  }

  recordMessageSent(): void {
    try {
      this.messagesSent += 1;
    } catch {
      /* no-op */
    }
  }

  recordAiCall(): void {
    try {
      this.aiCalls += 1;
    } catch {
      /* no-op */
    }
  }

  snapshot(): MetricsSnapshot {
    const byStatus: Record<string, number> = {};
    for (const [status, n] of this.requestsByStatus) byStatus[String(status)] = n;
    return {
      startedAt: this.startedAt.toISOString(),
      uptimeSeconds: Math.floor((Date.now() - this.startedAt.getTime()) / 1000),
      requestsTotal: this.requestsTotal,
      requestsByStatus: byStatus,
      errorsTotal: this.errorsTotal,
      messagesSent: this.messagesSent,
      aiCalls: this.aiCalls,
    };
  }
}
