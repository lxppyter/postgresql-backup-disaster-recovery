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

## 5. Still to measure

| Item | Step |
| ---- | ---- |
| Controlled data loss | r7 |
| Restore duration | r8 |
| Comparison with the reference values | r9 |
| Lost rows (RPO) and total recovery time (RTO) | r9 |
