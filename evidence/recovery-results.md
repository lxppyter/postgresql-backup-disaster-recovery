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

## 3. Still to measure

| Item | Step |
| ---- | ---- |
| Roles (globals) backup | r5 |
| Rows added after the backup | r6 |
| Controlled data loss | r7 |
| Restore duration | r8 |
| Comparison with the reference values | r9 |
| Lost rows (RPO) and total recovery time (RTO) | r9 |
