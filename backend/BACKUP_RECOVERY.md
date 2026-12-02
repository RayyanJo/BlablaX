# BlablaX Backend — Backup & Recovery (Phase 9–10)

Status: **documentation + procedures only.** No backup job, cron, or
retention policy is implemented or scheduled in this codebase. The
procedures below are the operator runbook to follow on a host that
has Postgres, Redis and S3-compatible storage (see
`docker-compose.yml` for the local stack). RPO/RTO figures are
**targets, not guarantees** — nothing here has been rehearsed
against a live stack on this VM (no Postgres/Redis/Docker here).

## 1. What must be backed up

| Data | Lives in | Backup method |
|---|---|---|
| Postgres (users, conversations, messages, sessions, media metadata, ai_usage, and — once migrated — communities, channels, message_deliveries, audit_logs, user_two_factor, prekeys) | `postgres:16` volume | `pg_dump` (logical) + WAL archiving for point-in-time recovery |
| Redis (presence counts, offline queues, rate-limit buckets) | `redis:7` AOF/RDB | RDB snapshot + AOF; see §3 — Redis data is largely reconstructable |
| S3/MinIO media objects | `minio` volume / S3 bucket | Bucket replication / versioning + object copy |
| Secrets (JWT secrets, provider keys, LiveKit keys, TOTP encryption key, FCM/APNs credentials) | Secrets manager / KMS | Secrets-manager backup + rotation runbook — NEVER in a DB/S3 backup |

In-memory stores (used when `DATABASE_URL` / `REDIS_URL` are unset)
cannot be backed up at all: data is lost on restart by design. Do not
run production in in-memory mode.

## 2. Postgres — backup

```bash
# Full logical backup (nightly, retained 30 days; keep 7 daily + 4 weekly copies)
pg_dump -h "$PGHOST" -U "$PGUSER" -d blablax -Fc -f "blablax-$(date +%F).dump"

# Or plain SQL (simpler to inspect, slower to restore for large DBs)
pg_dump -h "$PGHOST" -U "$PGUSER" -d blablax -f "blablax-$(date +%F).sql"
```

For point-in-time recovery, enable WAL archiving (`archive_mode =
on`, `archive_command` shipping WAL segments to durable storage)
and take weekly base backups with `pg_basebackup`. Test the restore
(§5) — an untested backup is not a backup.

## 3. Redis — backup

Redis holds presence (rebuilt on reconnect), the offline message
queue (survives a backend restart via AOF, but NOT Redis data loss),
and rate-limit buckets (rebuilt). It is therefore **not** in the
critical path for data durability, but the offline queue is user
data in flight:

```bash
# RDB snapshot (on the Redis host; copy the dump off-host)
redis-cli -h "$REDIS_HOST" BGSAVE
cp /data/dump.rdb "redis-$(date +%F).rdb"
```

Keep AOF enabled (`appendonly yes` in the compose stack) so a Redis
restart replays the queue instead of dropping it. RPO target for the
offline queue: 1 minute (AOF `everysec`); RTO target: 5 minutes.

## 4. S3 / MinIO media — backup

- Enable bucket versioning on the media bucket so an overwrite or
  delete is recoverable.
- Replicate the bucket to a second region/bucket (MinIO bucket
  replication, or S3 cross-region replication) and/or take a nightly
  object copy (`aws s3 sync s3://blablax-media s3://blablax-media-backup`).
- Media metadata lives in Postgres (`media_assets`); a media restore
  is only consistent if the Postgres backup and the object backup are
  from the same window — take them together and record the timestamps.

## 5. Restore procedure (Postgres)

```bash
# 1. Stop the backend (no writes during restore).
# 2. Recreate the database and restore the dump:
createdb -h "$PGHOST" -U "$PGUSER" blablax
pg_restore -h "$PGHOST" -U "$PGUSER" -d blablax -c "blablax-2026-12-01.dump"
#    (for a plain-SQL dump: psql -h "$PGHOST" -U "$PGUSER" -d blablax -f blablax-2026-12-01.sql)
# 3. Re-apply any migration that post-dates the backup (npm run migrate).
# 4. Verify: row counts on users/conversations/messages, then start the backend.
# 5. Check /health reports db: ok, then smoke-test login + message send.
```

For point-in-time recovery: restore the base backup, then replay WAL
segments up to the target time (`recovery_target_time`), then promote.

## 6. Targets (not guarantees)

| Scenario | RPO target | RTO target |
|---|---|---|
| Postgres (nightly dump + WAL archiving) | 5 minutes (with WAL) / 24 h (dump only) | 1 hour |
| Redis offline queue (AOF) | 1 minute | 5 minutes |
| Media objects (versioning + replication) | ~0 (versioned) | 30 minutes |
| Full stack loss (restore from off-site backups) | 24 h | 4 hours |

These targets have **never been rehearsed on this VM**. The first
live rehearsal (restore a dump into a scratch Postgres, boot the
backend against it, verify `/health` + a login) is required before
any production claim is made about them.

## 7. What is still missing

- No scheduled backup job (cron / Kubernetes CronJob) exists.
- No backup monitoring/alerting (a failed `pg_dump` currently
  notifies nobody).
- No off-site copy is configured anywhere.
- The in-memory audit log, 2FA store, E2EE key bundles, call state
  and notification state are not in any backup until their Postgres
  migrations land (each module's header documents this).
- Secrets rotation + secrets-manager backup is an operator process,
  not code.
