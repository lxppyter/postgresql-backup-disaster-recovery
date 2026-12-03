# Backup Policy

🇬🇧 **English** | 🇹🇷 [Türkçe](BACKUP_POLICY.tr.md)

This policy describes how `shop_recovery` is backed up, where the backups are kept and how they are tested. The targets are compared with what was actually measured in this lab ([results](../evidence/recovery-results.md)).

> This is a lab policy for a small database on one computer. Section 7 lists what a production system would need on top of it.

## 1. Scope

| What | How | Why |
| ---- | --- | --- |
| Database `shop_recovery` | `pg_dump`, **Custom** format (pgAdmin *Backup...*) | Tables, data, definitions, table privileges and database properties |
| Roles of the server (globals) | `pg_dumpall --globals-only` (pgAdmin *Backup Globals...*) | Roles and memberships are server-wide and are **not** in a database backup |

Both files are needed for a full recovery. A database backup without the matching globals file is incomplete.

## 2. Targets

| Target | Value | Meaning |
| ------ | ----- | ------- |
| **RPO** (maximum data loss) | 24 hours | At most one day of changes may be lost |
| **RTO** (maximum time to recover) | 1 hour | From the incident to a verified, usable database |

### Measured in this lab

| | Target | Measured | Verdict |
| - | ------ | -------- | ------- |
| RPO | 24 h | 1 h 16 min (500 orders, 1,000 items) | ✅ within target |
| RTO, same server | 1 h | 28 min 22 s | ✅ within target |
| Restore duration (`pg_restore`) | — | 0.69 s | most of the RTO was human work |

The RPO was within target only because the incident happened soon after the backup. With one backup a day, the **worst case** is close to 24 hours of lost data.

## 3. Schedule and retention

| Backup | When | Keep |
| ------ | ---- | ---- |
| Database (Custom) | Every day, outside business hours | 7 daily copies |
| Globals | Every day, and after every role change | 7 daily copies |
| Weekly copy | The Sunday backup | 4 weekly copies |
| Before risky changes | Before a migration or a large manual change | Until the change is confirmed |

In this lab the backups were taken by hand. Running them on a schedule (for example with a scheduled task or `cron`) is the first step towards production.

## 4. Storage

- **Never inside the Git repository** and never committed. `.gitignore` blocks `*.backup`, `*.dump`, `*.tar`, `backups/` and `globals*.sql`, but files are kept outside the repository anyway.
- **Not on the database server's own disk or volume.** A backup that shares the disk with the database is lost together with it.
- **3-2-1 rule** (goal): 3 copies of the data, on 2 different kinds of storage, 1 of them in another location.
- **Treat the globals file like a password file:** it contains the password hashes of every role. Limit who can read it; never paste it or show it in a screenshot.
- **Encrypt backups** that leave the computer. A backup contains every row of the database.

In this lab: one copy, on the same computer, outside the repository. That meets none of the 3-2-1 goals; see section 7.

## 5. Verification

A backup is only trusted after it has been restored and checked.

| Check | When | How |
| ----- | ---- | --- |
| Backup finished | After every backup | pgAdmin *Processes*: status *Successfully completed*, file size not zero |
| Reference values | At backup time | [`06_validate_recovery.sql`](../sql/06_validate_recovery.sql): row counts, checksums, integrity checks, identity positions |
| Test restore, same server | Every month | [Runbook, scenario A](RECOVERY_RUNBOOK.md#scenario-a-data-loss-on-a-running-server), into a new database, then delete it |
| Test restore, new server | Every 6 months | [Runbook, scenario B](RECOVERY_RUNBOOK.md#scenario-b-the-whole-server-is-lost), on an empty test server, then delete it |

Every test restore records its duration and its result, as in [the results file](../evidence/recovery-results.md).

## 6. Roles and responsibilities

| Task | Who |
| ---- | --- |
| Taking and storing backups | DBA |
| Monthly test restore and its record | DBA |
| Deciding to restore in an incident | DBA together with the application owner |
| Access to backup files and the globals file | DBA only |

## 7. Known limitations

| Limitation | Risk | What would fix it |
| ---------- | ---- | ----------------- |
| Backups are taken by hand | A forgotten backup makes the RPO grow | A scheduled job with an alert when it fails |
| One copy, on the same computer | A disk failure, theft or ransomware loses database and backup together | 3-2-1: a second disk and an off-site or cloud copy |
| Logical backups only, no PITR | Up to 24 hours of data can be lost; no going back to a chosen minute | WAL archiving with base backups (for example pgBackRest) |
| No encryption | A stolen backup file exposes all data | Encrypted backups and encrypted storage |
| No standby server | A lost server means rebuilding from files (measured in r10) | Streaming replication to a standby |
