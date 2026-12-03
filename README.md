# PostgreSQL Backup and Disaster Recovery

🇬🇧 **English** | 🇹🇷 [Türkçe](README.tr.md)

A hands-on lab project in which I back up a PostgreSQL 18 database, simulate accidental data loss, restore the backup and prove with SQL that the restored data matches the backup.

> **Status:** Complete. Backup, data loss, restore, validation and a full rebuild on a second server are done and measured.
>
> This is a personal lab project, not production experience. All data is synthetic.
>
> **Language note:** English is the main language of this repository. Copies of the SQL files with Turkish learning notes are in [`sql/tr/`](sql/tr/); their code is identical.

> 📚 **Learning from this project?** Start with the [Learning Notes](docs/LEARNING_NOTES.md).

## Results at a glance

| Measurement | Result |
| ----------- | ------ |
| Backup (Custom format) | 0.66 s, 2.48 MB for a 49 MB database |
| Incident | `DELETE` without `WHERE`: all 251,000 order items gone |
| Restore into a new database | 0.69 s |
| Validation | **12 of 12** reference values match (row counts, checksums, integrity, identity positions) |
| Data lost (RPO) | 500 orders and 1,000 items written in the 1 h 16 min after the backup |
| Recovery time (RTO) | **28 min 22 s** from incident to verified recovery; the restore was under 1 s of it |
| Security finding | A restore into a new database left `CONNECT` open to every role; detected and fixed |
| Lost server | Rebuilt from two files on an empty server in 0.72 s; data, roles, ownership and privileges verified |

Details: [recovery results](evidence/recovery-results.md).

## 1. Goal

A backup that has never been restored is not a backup. This project:

1. takes a backup and records reference values (row counts and checksums) at backup time,
2. deletes data on purpose,
3. restores the backup into a new, empty database,
4. compares the restored data with the reference values,
5. measures how much data was lost (RPO) and how long recovery took (RTO).

## 2. Environment

This project uses the same Docker server as [postgresql-secure-administration](https://github.com/lxppyter/postgresql-secure-administration), with its own database, `shop_recovery`. The roles from that project already exist on the server.

```mermaid
flowchart LR
    A["pgAdmin 4 on Windows"] -->|"127.0.0.1:5433"| B["PostgreSQL 18 in Docker"]
    B --> C[("shopdb (project 1)")]
    B --> D[("shop_recovery (this project)")]
    A -->|"Backup / Restore"| E["Backup files outside the repository"]
```

## 3. Implementation

| Step | File                                             | Description                                                       |
| ---- | ------------------------------------------------ | ----------------------------------------------------------------- |
| 1    | [`sql/01_roles.sql`](sql/01_roles.sql)           | Roles (skip if they already exist from the first project)         |
| 2    | [`sql/02_database.sql`](sql/02_database.sql)     | `shop_recovery` database                                          |
| 3    | [`sql/03_schema.sql`](sql/03_schema.sql)         | `app` schema and three tables owned by `shop_owner`               |
| 4    | [`sql/04_privileges.sql`](sql/04_privileges.sql) | Least-privilege grants, as in the first project                   |
| 5    | [`sql/05_load_data.sql`](sql/05_load_data.sql)   | Deterministic test data: 10,000 customers, 100,000 orders, 250,000 items |
| 6    | [`sql/06_validate_recovery.sql`](sql/06_validate_recovery.sql) | Reference values: row counts, checksums, integrity checks, identity positions |
| 7    | [`sql/07_changes_after_backup.sql`](sql/07_changes_after_backup.sql) | 500 orders written after the backup: the data a restore will lose |
| 8    | [`sql/08_simulate_data_loss.sql`](sql/08_simulate_data_loss.sql) | The accident: a `DELETE` without `WHERE`, guarded so it runs only in `shop_recovery` |
| 9    | [`sql/09_after_restore_checks.sql`](sql/09_after_restore_checks.sql) | After the restore: refresh statistics, compare database privileges with the original |
| 10   | [`sql/10_fix_database_privileges.sql`](sql/10_fix_database_privileges.sql) | Restore the database-level privileges a restore into a new database does not bring back |
| 11   | [`sql/11_check_new_server.sql`](sql/11_check_new_server.sql) | Second server: roles, memberships, ownership and privileges after a full rebuild |

## 4. How to Reproduce

**Requirements:** Docker Desktop, pgAdmin 4, and the `db` service from the first project running.

1. Run [`sql/01_roles.sql`](sql/01_roles.sql) in the `postgres` database only if the roles do not exist yet.
2. Run [`sql/02_database.sql`](sql/02_database.sql) on its own in the `postgres` database.
3. Connect to `shop_recovery`, then run [`sql/03_schema.sql`](sql/03_schema.sql) and [`sql/04_privileges.sql`](sql/04_privileges.sql).
4. Run [`sql/05_load_data.sql`](sql/05_load_data.sql) without its last statement, then run the `VACUUM` statement on its own.
5. Run [`sql/06_validate_recovery.sql`](sql/06_validate_recovery.sql) as a whole file (F5) in `shop_recovery` and keep the result as the reference values.
6. In pgAdmin, right-click `shop_recovery` → **Backup...**, choose the **Custom** format and save the file **outside** the repository. Record the start time, duration and file size.
7. Right-click the **server** → **Backup Globals...** and save the roles file next to the backup, outside the repository. It contains password hashes: never commit it or show its content.
8. Run [`sql/07_changes_after_backup.sql`](sql/07_changes_after_backup.sql) once (F5) to simulate work done after the backup.
9. Run [`sql/08_simulate_data_loss.sql`](sql/08_simulate_data_loss.sql) once (F5) in `shop_recovery` and record `incident_time`.
10. Run `CREATE DATABASE shop_recovery_restored;` on its own in the `postgres` database. Right-click the new database → **Restore...**, choose the backup file and record the duration.
11. Run [`sql/09_after_restore_checks.sql`](sql/09_after_restore_checks.sql) in `shop_recovery_restored`, then [`sql/10_fix_database_privileges.sql`](sql/10_fix_database_privileges.sql), then the check again.
12. Run [`sql/06_validate_recovery.sql`](sql/06_validate_recovery.sql) in `shop_recovery_restored` and compare every value with the reference values.
13. *(Optional: lost server.)* Start a second, empty PostgreSQL 18 container on another port. Run the globals file on it first (without the `\restrict`/`\unrestrict` lines and the two `ROLE postgres` lines), then restore the backup from its `postgres` database with **Include CREATE DATABASE statement**. Check with [`sql/11_check_new_server.sql`](sql/11_check_new_server.sql) and [`sql/06_validate_recovery.sql`](sql/06_validate_recovery.sql), then delete the container.

**Never commit backup files, role dumps or the `secrets/` folder.** Backups are stored outside the repository.

## 5. Documentation

| Document | Contents |
| -------- | -------- |
| [Recovery results](evidence/recovery-results.md) | Every measurement: reference values, backup, data loss, restore, RPO and RTO, second server |
| [Backup policy](docs/BACKUP_POLICY.md) | What is backed up, how often, where it is kept, targets vs. measured values, known limitations |
| [Recovery runbook](docs/RECOVERY_RUNBOOK.md) | Step-by-step recovery for data loss on a running server and for a lost server, with a pitfalls checklist |
| [Learning notes](docs/LEARNING_NOTES.md) | Lessons, pitfalls and check questions for each step |

## Tech Stack

PostgreSQL 18 · Docker Compose · pgAdmin 4 · SQL
