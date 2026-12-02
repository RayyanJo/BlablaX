import { Module } from '@nestjs/common';
import { SecurityAuditService } from './security-audit.service';
import { GlobalRateLimitGuard, AuthRateLimitGuard, AiRateLimitGuard } from './rate-limit.guard';

/**
 * SecurityModule (Phase 9–10): provides the security audit service and
 * the HTTP rate-limit guards. Imported by AuthModule and AdminModule;
 * Nest shares the single module instance, so all importers see the
 * same in-memory audit store within one process.
 */
@Module({
  providers: [SecurityAuditService, GlobalRateLimitGuard, AuthRateLimitGuard, AiRateLimitGuard],
  exports: [SecurityAuditService, GlobalRateLimitGuard, AuthRateLimitGuard, AiRateLimitGuard],
})
export class SecurityModule {}
