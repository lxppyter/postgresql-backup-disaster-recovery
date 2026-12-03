# Recovery Results

🇬🇧 **English** | 🇹🇷 [Türkçe](recovery-results.tr.md)

Measurements from the backup and recovery exercise. Each section is filled in as the step is done.

## 1. Reference values at backup time

Taken with [`sql/06_validate_recovery.sql`](../sql/06_validate_recovery.sql) in `shop_recovery`. Screenshot: [`03_validation_baseline.png`](03_validation_baseline.png)

| Check | Value |
| ----- | ----- |
| customers rows | 10,000 |
| orders rows | 100,000 |
| order_items rows | 250,000 |
| customers checksum | `a338937201b03ac0d1df7ab5838a361d` |
| orders checksum | `3820602d46bcfab165a90e380bdde5a1` |
| order_items checksum | `693f771294d8d89b63e8ed1af5dc45dd` |
| Integrity checks (3) | all 0 |
| Last ids (customers / orders / order_items) | 10,000 / 100,000 / 250,000 |

## 2. Backup

Screenshots: [`04_backup_settings.png`](04_backup_settings.png), [`04_backup_completed.png`](04_backup_completed.png)

| Item | Value |
| ---- | ----- |
| Tool | pgAdmin 4 *Backup...* (`pg_dump` 18) |
| Format | Custom (`-Fc`, compressed) |
| Started | 2026-12-03 18:41:54 (local time) |
| Duration | 0.66 s |
| Database size | 49 MB |
| Backup file size | 2.48 MB |
| Stored | Outside the repository |

The backup is about 20 times smaller than the database: indexes are stored only as definitions and rebuilt during restore, free space in table pages is not copied, and the repetitive test data compresses well.

## 3. Roles backup (globals)

Screenshot: [`05_globals_completed.png`](05_globals_completed.png)

| Item | Value |
| ---- | ----- |
| Tool | pgAdmin 4 *Backup Globals...* (`pg_dumpall --globals-only`) |
| Started | 2026-12-03 19:05:39 (local time) |
| Duration | 0.11 s |
| Content | Roles, role memberships and role settings of the whole server; passwords as SCRAM-SHA-256 hashes |
| Stored | Outside the repository, next to the database backup |

The file is not committed and its content is not shown in any screenshot, because it contains the password hashes of every role, including `postgres`.

## 4. Changes after the backup

Written with [`sql/07_changes_after_backup.sql`](../sql/07_changes_after_backup.sql). Screenshot: [`06_changes_after_backup.png`](06_changes_after_backup.png)

| Item | Value |
| ---- | ----- |
| New orders | 500 (ids 100,001 – 100,500) |
| New order items | 1,000 |
| Revenue of the new orders | 350,000.00 |
| Written at | 2026-12-03 16:16:55 UTC (19:16:55 local time), about 35 minutes after the backup started |

All 500 orders have the same `created_at`, because `now()` returns the start time of the transaction, and the whole insert ran in one transaction.

These rows are **not** in the backup. A restore from it will lose them: this is the data loss the RPO describes.

## 5. Data loss (the incident)

Caused with [`sql/08_simulate_data_loss.sql`](../sql/08_simulate_data_loss.sql). Screenshot: [`07_data_loss.png`](07_data_loss.png)

| Item | Value |
| ---- | ----- |
| Incident | `DELETE FROM app.order_items;` run without its `WHERE` clause |
| Incident time | 2026-12-03 16:58:20 UTC (19:58:20 local time); the recovery clock (RTO) starts here |
| Rows deleted | 251,000 order items (all of them) |
| Rows left | 100,500 orders, 0 order items |

The integrity checks of the validation query would not catch this: with no items left, there are no orphan items and no wrong totals to count. Only the row counts and checksums show the loss.

## 6. Restore

Restored into a new, empty database `shop_recovery_restored`; the damaged `shop_recovery` was left untouched. Screenshots: [`08_restore_completed.png`](08_restore_completed.png), [`08_privileges_before_fix.png`](08_privileges_before_fix.png), [`08_privileges_after_fix.png`](08_privileges_after_fix.png)

| Item | Value |
| ---- | ----- |
| Tool | pgAdmin 4 *Restore...* (`pg_restore` 18) |
| Started | 2026-12-03 20:05:49 local time (17:05:49 UTC), about 7.5 minutes after the incident |
| Duration | 0.69 s |
| Planner statistics after restore | missing (not in the dump); refreshed with `ANALYZE` in [`09_after_restore_checks.sql`](../sql/09_after_restore_checks.sql) |
| Database privileges after restore | `NULL` (defaults): **PUBLIC could connect** |
| Database privileges after the fix | same as the original, PUBLIC cannot connect ([`10_fix_database_privileges.sql`](../sql/10_fix_database_privileges.sql)) |

The restore itself took less than a second. Almost all of the time between the incident and the restore went into the human steps: noticing, deciding, creating the database and filling in the dialog.

## 7. Comparison with the reference values

[`sql/06_validate_recovery.sql`](../sql/06_validate_recovery.sql) was run again, this time in `shop_recovery_restored`. Screenshot: [`09_validation_restored.png`](09_validation_restored.png)

**Result: all 12 values are identical to the reference values in section 1**: row counts, the three checksums, the three integrity checks and the three identity positions. The restored database is an exact copy of the database at backup time.

Verified at 2026-12-03 17:26:42 UTC (20:26:42 local time).

## 8. RPO and RTO

### Data lost (RPO)

| Item | Value |
| ---- | ----- |
| Time window not covered by the backup | 18:41:54 → 19:58:20 local time: **1 h 16 min 26 s** (backup start → incident) |
| Orders lost | **500** (ids 100,001 – 100,500), revenue 350,000.00 |
| Order items lost | **1,000** |
| Order items recovered | 250,000 of 251,000 |

The 500 lost orders still exist in the damaged `shop_recovery`; only their items were deleted. Their order rows could be copied into the restored database, but their items are gone for good: they were written after the backup and deleted by the incident.

### Recovery time (RTO)

| Phase | From → to (UTC) | Duration |
| ----- | --------------- | -------- |
| Incident → restore started | 16:58:20 → 17:05:49 | 7 min 28 s |
| Restore (`pg_restore`) | 17:05:49 → 17:05:50 | 0.69 s |
| Checks, privilege fix and validation | 17:05:50 → 17:26:42 | 20 min 52 s |
| **Total: incident → verified recovery** | 16:58:20 → 17:26:42 | **28 min 22 s** |

### What the numbers say

- The restore itself took **less than 1 second** of the 28 minutes. The recovery time was spent on people and process: noticing, deciding, creating the database, checking privileges and validating. A written runbook shortens exactly these steps.
- The data loss is set by **how old the last backup is**, not by how fast the restore runs. With one backup taken by hand, everything since that backup is at risk. More frequent backups or WAL archiving with point-in-time recovery would reduce it.
- A restore into a new database **does not bring back database-level privileges**: without the check in step r8, every role on the server could have connected to the restored database.
- This is a small lab database on one computer. The times show the method, not what a production database would need.

## 9. Second server: rebuilding after a lost server (optional)

A second, empty PostgreSQL 18 container (port 5434, no volume) stood in for a brand-new server. Only the two backup files were used. Screenshots: [`10_new_server_restore.png`](10_new_server_restore.png), [`10_new_server_checks.png`](10_new_server_checks.png), [`10_new_server_validation.png`](10_new_server_validation.png)

| Step | What was done | Result |
| ---- | ------------- | ------ |
| 1 | Globals file run in the `postgres` database, without the `\restrict`/`\unrestrict` lines and the two `ROLE postgres` lines | All application roles and memberships created |
| 2 | Backup restored from the `postgres` database with **Include CREATE DATABASE statement** (`pg_restore --create`), on 2026-12-03 | 0.72 s, no errors |
| 3 | [`sql/11_check_new_server.sql`](../sql/11_check_new_server.sql) | Roles present, database privileges same as the original, PUBLIC cannot connect, `shop_owner` owns the schema and all tables |
| 4 | [`sql/06_validate_recovery.sql`](../sql/06_validate_recovery.sql) | All 12 values identical to the reference values |
| 5 | Test server removed from pgAdmin, container stopped and deleted | No extra copy of the data and password hashes left |

**Why the order matters (tested before this run on throwaway servers):** restoring the backup *before* the roles gives 10 errors. The schema and tables are then owned by `postgres`, the table grants are missing and PUBLIC can connect, **while all checksums still match**. Data checks alone would call that restore a success.

**Why `--create` here but not in step r8:** with `--create`, the restore creates the database itself and applies its stored privileges, so the r8 problem does not appear. In r8 it could not be used, because a database named `shop_recovery` already existed on the same server.
