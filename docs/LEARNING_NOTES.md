# Learning Notes

🇬🇧 **English** | 🇹🇷 [Türkçe](LEARNING_NOTES.tr.md)

These notes turn this project into a course. Each lesson lists the topics to learn, the pitfalls that are easy to miss, and a few questions to check yourself. New lessons are added as the project moves forward.

**How to study:** read the key points, run the linked SQL in a throwaway database, answer the check questions **before** you open the answers, and come back a week later to answer them again.

## Contents

1. [Backup and recovery basics](#1-backup-and-recovery-basics)

---

## 1. Backup and recovery basics

**Files:** [`sql/02_database.sql`](../sql/02_database.sql), [`sql/03_schema.sql`](../sql/03_schema.sql), [`sql/04_privileges.sql`](../sql/04_privileges.sql)

**Key points**

- A backup is only proven when it has been **restored and checked**. Taking a backup is half the job.
- **Logical backup** (`pg_dump`): writes table definitions and data to a file. It can restore one database, or parts of it, into any server of the same or a newer major version.
- **Physical backup** (base backup + WAL): a copy of the data files plus the write-ahead log. It allows **point-in-time recovery (PITR)**: going back to a chosen moment.
- **RPO** (Recovery Point Objective): how much data loss is acceptable. With one backup a day, up to one day of changes can be lost.
- **RTO** (Recovery Time Objective): how long the system may be down until it is back and verified.
- **Roles belong to the server, not to a database.** A database backup does not contain them; they are backed up separately (pgAdmin: *Backup Globals*).
- A Docker volume is **not** a backup. It is the only copy of the data. A `DELETE` is written to it like any other change.

**Pitfalls**

- ⚠️ Keep backup files **outside** the Git repository. A backup contains all the data; a role dump can contain password hashes.
- ⚠️ `CREATE DATABASE` cannot run inside a transaction block. Run it on its own.
- ⚠️ Database-level grants (`CONNECT`, the `REVOKE ... FROM PUBLIC`) are stored with the database itself. A restore into a new, empty database may not bring them back. Step r8 checks this.

<details>
<summary>Check yourself</summary>

1. You take a backup every night at 02:00. A table is deleted by mistake at 17:00. Without PITR, how much data is lost at most?
   → All changes since 02:00, about 15 hours.
2. Why is the Docker volume not a backup?
   → It is the only copy of the data. Deletions and corruption are written to it too.
3. You restore `shop_recovery` on a brand-new server. The tables come back, but `app_user` does not exist. Why?
   → Roles are server-wide and are not part of a database backup. They need a separate globals backup.

</details>
