/**
 * BlablaX — Admin audit log (Phase 5–8).
 *
 * Audit entries record admin actions (ban/unban, plan change, report
 * resolution) and are listed by GET /admin/audit-log together with
 * agent-runtime audit entries (see AgentRuntimeService.getAllAuditLog).
 *
 * HONEST STORAGE NOTE: there is NO `audit_logs` table in
 * migrations/001_init.sql (see migrations/MIGRATION_NOTE_002.md for the
 * proposed DDL). Until that migration lands, entries live in this
 * clearly-labelled in-memory store — lost on restart, process-local,
 * and NOT a durable compliance record. Entries contain metadata only
 * (actor, action, target id, reason codes) — never message content or
 * secrets. Do not present this as a durable audit trail.
 */
import { Injectable } from '@nestjs/common';
import { v4 as uuid } from 'uuid';

export interface AdminAuditEntry {
  id: string;
  actorId: string;
  action: string;
  targetId?: string;
  detail: Record<string, unknown>;
  source: 'admin';
  createdAt: Date;
}

@Injectable()
export class AdminAuditService {
  private readonly entries: AdminAuditEntry[] = [];

  append(actorId: string, action: string, targetId?: string, detail: Record<string, unknown> = {}): AdminAuditEntry {
    const entry: AdminAuditEntry = { id: uuid(), actorId, action, targetId, detail, source: 'admin', createdAt: new Date() };
    this.entries.push(entry);
    return entry;
  }

  list(limit = 100): AdminAuditEntry[] {
    return [...this.entries].slice(-limit).reverse();
  }
}
