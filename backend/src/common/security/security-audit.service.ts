/**
 * BlablaX — Security audit log for authentication failures (Phase 9–10).
 *
 * Auth failures (wrong password, unknown account, bad/expired TOTP,
 * exhausted recovery codes) are recorded here as metadata-only entries:
 * action, account identifier (email), client IP when the HTTP layer
 * supplies it, timestamp. NEVER a password, TOTP code, token, or secret.
 *
 * HONEST STORAGE NOTE: same limitation as AdminAuditService — there is
 * no `audit_logs` table in migrations/001_init.sql yet (proposed DDL in
 * migrations/MIGRATION_NOTE_002.md). Until that migration lands, entries
 * live in this clearly-labelled in-memory store: lost on restart,
 * process-local, NOT a durable compliance record. The admin audit-log
 * endpoint merges these entries with admin + agent-runtime entries.
 */
import { Injectable } from '@nestjs/common';
import { v4 as uuid } from 'uuid';

export interface SecurityAuditEntry {
  id: string;
  actorId: string; // account identifier supplied at login (email); '' when unknown
  action: string; // e.g. 'auth.login_failed', 'auth.two_factor_failed'
  targetId?: string;
  detail: Record<string, unknown>;
  source: 'security';
  createdAt: Date;
}

@Injectable()
export class SecurityAuditService {
  private readonly entries: SecurityAuditEntry[] = [];

  append(
    action: string,
    actorId: string,
    detail: Record<string, unknown> = {},
    targetId?: string,
  ): SecurityAuditEntry {
    const entry: SecurityAuditEntry = {
      id: uuid(),
      actorId,
      action,
      targetId,
      detail,
      source: 'security',
      createdAt: new Date(),
    };
    this.entries.push(entry);
    return entry;
  }

  list(limit = 100): SecurityAuditEntry[] {
    return [...this.entries].slice(-limit).reverse();
  }
}
