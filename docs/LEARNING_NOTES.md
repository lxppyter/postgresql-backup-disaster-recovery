# Learning Notes

🇬🇧 **English** | 🇹🇷 [Türkçe](LEARNING_NOTES.tr.md)

These notes turn this project into a course. Each lesson lists the topics to learn, the pitfalls that are easy to miss, and a few questions to check yourself. New lessons are added as the project moves forward.

**How to study:** read the key points, run the linked SQL in a throwaway database, answer the check questions **before** you open the answers, and come back a week later to answer them again.

## Contents

1. [Backup and recovery basics](#1-backup-and-recovery-basics)
2. [Server, databases and test data](#2-server-databases-and-test-data)
3. [Proving that two copies of data are the same](#3-proving-that-two-copies-of-data-are-the-same)
4. [Taking a logical backup](#4-taking-a-logical-backup)
5. [Backing up roles (globals)](#5-backing-up-roles-globals)
6. [Data loss and RPO](#6-data-loss-and-rpo)
7. [Restoring and verifying](#7-restoring-and-verifying)
8. [Rebuilding a lost server](#8-rebuilding-a-lost-server)
9. [Backup policy and runbook](#9-backup-policy-and-runbook)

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

---

## 2. Server, databases and test data

**File:** [`sql/05_load_data.sql`](../sql/05_load_data.sql)

**Key points**

- One PostgreSQL server (also called a **cluster**) holds many databases. The Docker container runs one server; the `pgdata` volume holds that server's whole data directory: every database plus the shared catalogs.
- The hierarchy is: **server → database → schema → table**. **Roles** sit at server level, next to the databases, in the shared catalog `pg_authid`. Every database sees the same roles.
- That is why `shop_recovery` could use `shop_owner` without running `01_roles.sql` again.
- **Deterministic test data** (no `random()`, no `now()`) gives the same rows on every run, so counts and checksums can be compared between rebuilds.
- `generate_series` plus arithmetic (`g % 4`, `1 + g % 10000`) spreads values evenly without random numbers.
- An `UPDATE` of every row leaves one dead tuple per row. Run `VACUUM (ANALYZE)` after a bulk load: it removes the dead tuples and refreshes the statistics the planner uses.

**Pitfalls**

- ⚠️ `VACUUM` cannot run inside a transaction block. In pgAdmin, run it on its own.
- ⚠️ PostgreSQL creates an index for a primary key, but **not** for a foreign key. `order_items.order_id` has no index. A query that looks up items per order one by one (a correlated subquery) scans 250,000 rows 100,000 times and seems to hang. Compare totals with a `JOIN` and `GROUP BY` instead. Indexing is the topic of the third project.

<details>
<summary>Check yourself</summary>

1. You create a role while connected to `shopdb`. Can you use it in `shop_recovery` without creating it again?
   → Yes. Roles belong to the server, not to a database.
2. Why does the load script avoid `random()` and `now()`?
   → So every run produces the same rows, and counts and checksums can be compared.
3. Does `FOREIGN KEY (order_id) REFERENCES app.orders (id)` create an index on `order_items.order_id`?
   → No. Only the referenced primary key has an index.

</details>

---

## 3. Proving that two copies of data are the same

**File:** [`sql/06_validate_recovery.sql`](../sql/06_validate_recovery.sql)

**Key points**

- "The restore finished without errors" does not prove the data is correct. Compare **reference values** taken at backup time with the same values taken after the restore.
- **Row counts** show that rows are missing or extra, but not that their content is right.
- A **checksum** (`md5(string_agg(t::text, '|' ORDER BY t.id))`) turns a whole table into one short value. If a single character in a single row changes, the checksum changes.
- `ORDER BY t.id` is required: without it the rows can come in a different order and the same data gives a different checksum.
- **Integrity checks** (orphan rows, wrong totals) look at the data itself, because a restore that fails halfway can leave tables loaded without their constraints.
- **Identity positions** (`pg_sequences.last_value`) must come back too. If a sequence restarts lower, the next `INSERT` tries to reuse an existing id and fails.

**Pitfalls**

- ⚠️ `t::text` prints a `timestamptz` in the **session's time zone**. Tested: the same `customers` table gives `a338937201b03ac0d1df7ab5838a361d` with `TimeZone = 'UTC'` and `ac84a664bc212176de9050ecbaf9ce66` with `Europe/Istanbul`. That is why the file starts with `SET TimeZone = 'UTC'` and `SET DateStyle = 'ISO, MDY'`.
- ⚠️ pgAdmin shows only the result of the **last** statement. The file therefore returns everything in one result set.
- ⚠️ MD5 is fine for spotting accidental differences; it is not a security feature. Do not use it to protect passwords or against deliberate tampering.

<details>
<summary>Check yourself</summary>

1. After a restore, every table has the right row count, but one customer's e-mail address is different. Which check catches it: the row count or the checksum?
   → The checksum. The row count is still the same.
2. You run the validation file without the `SET TimeZone` line, once from a session in UTC and once from a session in Europe/Istanbul. Will the `orders` checksums match?
   → No. `created_at` is printed differently, so the text and the checksum change, even though the data is the same.
3. Why does the file return one result set instead of four separate `SELECT`s?
   → pgAdmin shows only the last statement's result; one set is also easier to screenshot and compare.

</details>

---

## 4. Taking a logical backup

**Results:** [`evidence/recovery-results.md`](../evidence/recovery-results.md)

**Key points**

- pgAdmin's *Backup...* runs `pg_dump` on your computer. It connects to the server like any client, so the backup file is written to your Windows disk, not inside the container.
- `pg_dump` takes a consistent snapshot: the file shows the database as it was at the moment the dump started, even if users keep writing during the dump.
- **Formats:**
  - **Plain** (`.sql`): readable SQL text. Restored with `psql`. All or nothing.
  - **Custom** (`-Fc`): one compressed file. Restored with `pg_restore`, which can pick single tables and restore in parallel. The usual choice.
  - **Directory** (`-Fd`): one file per table; it can also be **dumped** in parallel. Useful for large databases.
  - **Tar** (`-Ft`): like Custom, but not compressed.
- A dump stores **table data and object definitions**. Indexes are stored only as `CREATE INDEX` statements and are rebuilt during restore. That is why the 49 MB database became a 2.48 MB file, and why restore can take much longer than backup.
- Record the **start time**: everything written after that moment is not in the backup. This is the basis of the RPO.

**Pitfalls**

- ⚠️ Store the file outside the repository and outside the server's own disk or volume. A backup on the same disk is lost together with the disk.
- ⚠️ `pg_dump` backs up **one database**. Roles and tablespaces are not in it; they need a separate globals backup (next lesson).
- ⚠️ The `pg_dump` version must be the same as the server's or newer. pgAdmin's *Binary path* setting chooses which one runs.

<details>
<summary>Check yourself</summary>

1. The backup file is 2.48 MB, the database is 49 MB. Does the backup contain the data of the `order_items` primary key index? Answer yes/no with one reason.
   → No. Only the definition is stored; the index is rebuilt during restore.
2. The dump starts at 18:41:54 and takes 0.66 s. An order is inserted at 18:42:10. Is it in the backup?
   → No. It was written after the snapshot was taken.
3. You need to restore only `app.customers` from last night's backup. Plain or Custom: which format lets you do this directly?
   → Custom. `pg_restore` can select a single table; a Plain file has to be edited by hand.

</details>

---

## 5. Backing up roles (globals)

**Results:** [`evidence/recovery-results.md`](../evidence/recovery-results.md)

**Key points**

- *Globals* are the objects that belong to the whole server, not to one database: **roles**, role memberships, role settings and tablespaces. pgAdmin's *Backup Globals...* runs `pg_dumpall --globals-only`.
- A full recovery on a new server goes in this order: **1. globals, 2. database.** If the roles do not exist yet, the restore cannot set owners or grants and reports errors.
- Passwords are stored as **SCRAM-SHA-256 hashes**, not as plain text. A hash cannot be turned back into the password.
- The file is still sensitive. Whoever has a hash can **guess offline**: try millions of passwords on their own computer and compare each result with the hash. There is no login log, no lockout and no time limit. The salt and the 4,096 iterations slow this down, but a weak password still falls. The file also lists every role name, which is a map for an attacker.

**Pitfalls**

- ⚠️ Never commit the globals file, never paste it anywhere and never show its content in a screenshot. Treat it like a password file.
- ⚠️ Database-level grants (`GRANT CONNECT ON DATABASE`) are **not** in the globals file. They belong to the database and only come back if the database itself is restored with its properties. Step r8 shows what happens when they are missing.
- ⚠️ If the file must be shared (for example, to rebuild a test server), `pg_dumpall --globals-only --no-role-passwords` writes the roles without any password; passwords are then set again by hand.

<details>
<summary>Check yourself</summary>

1. The globals file shows `SCRAM-SHA-256$4096:...` for `app_user`. Is the password in it as plain text or as a hash?
   → A hash.
2. Why should that file still stay out of GitHub?
   → Anyone can guess passwords against the hash offline, without limits; weak passwords are found. It also reveals all role names.
3. On a brand-new server you restore the `shop_recovery` backup first and the globals file second. What goes wrong?
   → The owner and grant statements fail, because the roles do not exist yet during the restore.

</details>

---

## 6. Data loss and RPO

**Files:** [`sql/07_changes_after_backup.sql`](../sql/07_changes_after_backup.sql), [`sql/08_simulate_data_loss.sql`](../sql/08_simulate_data_loss.sql) · **Results:** [`evidence/recovery-results.md`](../evidence/recovery-results.md)

**Key points**

- The most common cause of data loss is a **person**, not a broken disk: a `DELETE` or `UPDATE` without `WHERE`, a script run in the wrong database, a dropped table.
- With autocommit on, a statement is permanent as soon as it finishes. PostgreSQL has no "undo"; only a backup (or PITR) brings the data back.
- Everything written **after** the backup started is not in it. That is the data a restore loses, and measuring it gives the real **RPO**: as time (backup start → incident) and as rows (here 500 orders and 1,000 items).
- Record the id positions at backup time. Rows with a higher id after the incident are exactly the rows that will be lost.

**Pitfalls**

- ⚠️ Put a guard into destructive scripts: `IF current_database() <> 'expected' THEN RAISE EXCEPTION ...`. Two databases can have tables with the same names.
- ⚠️ For manual changes in production: `BEGIN;` → run the change → check the reported row count → `COMMIT;` only if it is right, otherwise `ROLLBACK;`.
- ⚠️ `now()` returns the **start time of the transaction**, so every row inserted in one transaction gets the same time. `clock_timestamp()` returns the real current time.
- ⚠️ Integrity checks do not catch an emptied table: no rows means no broken rows. Row counts and checksums do.

<details>
<summary>Check yourself</summary>

1. After `DELETE FROM app.order_items;` the check "orphan order_items (no matching order)" shows how many rows?
   → 0. There are no items left that could be orphans.
2. 500 orders are inserted in one transaction with `created_at DEFAULT now()`. How many different `created_at` values do you get?
   → One. `now()` is fixed for the whole transaction.
3. The backup started at 18:41:54, the incident happened at 19:58:20. How much time is not covered by the backup?
   → 1 h 16 min 26 s.

</details>

---

## 7. Restoring and verifying

**Files:** [`sql/09_after_restore_checks.sql`](../sql/09_after_restore_checks.sql), [`sql/10_fix_database_privileges.sql`](../sql/10_fix_database_privileges.sql), [`sql/06_validate_recovery.sql`](../sql/06_validate_recovery.sql) · **Results:** [`evidence/recovery-results.md`](../evidence/recovery-results.md)

**Key points**

- Restore into a **new database** first and leave the damaged one alone: it may still hold data that is not in the backup (here, the 500 orders).
- After the restore, in this order: refresh statistics (`ANALYZE`), check database privileges, then compare every reference value. Only then is the recovery finished, and only then does the RTO clock stop.
- Sequences come back at their **backup-time position**. The next insert reuses ids that were already handed out after the backup (and maybe sent to customers). Move them past the lost range, for example `SELECT setval('app.orders_id_seq', 100500);`.
- To copy lost rows back with their original ids into a `GENERATED ALWAYS` identity column, the insert needs `OVERRIDING SYSTEM VALUE`; afterwards, move the sequence with `setval`.
- The restore itself is usually the shortest part of the RTO. Here it took 0.69 s of 28 min 22 s; the rest was people and process.

**Pitfalls**

- ⚠️ A database created by `CREATE DATABASE` has default privileges (`datacl` is `NULL`): **PUBLIC can connect**. A restore without `--create` fills the tables but does not restore the database's own `REVOKE`/`GRANT`. Compare `pg_database.datacl` with the original and fix it.
- ⚠️ `pg_dump` does not include planner statistics by default. Until `ANALYZE` runs, query plans are based on rough guesses.
- ⚠️ "The restore finished without errors" is not the end of a recovery. The validation against reference values is.

<details>
<summary>Check yourself</summary>

1. A role that is not a member of `app_rw` or `app_ro` tries to connect to the restored database before the privilege fix. Does it get in?
   → Yes. `datacl` is `NULL`, so PUBLIC has `CONNECT`.
2. After the restore, what does `last id: orders_id_seq` show, and what will the next new order's id be?
   → 100000, and the next order gets 100001: an id that already belonged to a lost order.
3. You copy orders 100,001–100,500 from the damaged database into the restored one. What do you recover, and what is still lost?
   → Recovered: the 500 order rows (customer, status, total, time). Lost: their 1,000 items, which are in neither database.

</details>

---

## 8. Rebuilding a lost server

**File:** [`sql/11_check_new_server.sql`](../sql/11_check_new_server.sql) · **Results:** [`evidence/recovery-results.md`](../evidence/recovery-results.md)

**Key points**

- When the whole server is gone, you need **two files**: the globals (roles) and the database backup. One without the other is not a recovery.
- The order is fixed: **1. globals, 2. database.** The backup refers to roles by name (`OWNER TO shop_owner`, `GRANT ... TO app_ro`); if they do not exist yet, those statements fail.
- Restore with **`--create`** (pgAdmin: *Include CREATE DATABASE statement*), connected to the `postgres` database. The restore then creates the database and applies its stored privileges and settings.
- After a full rebuild, check two different things: **the data** (`06_validate_recovery.sql`) and **the security** (`11_check_new_server.sql`: roles, memberships, ownership, privileges).
- A test server holding a copy of production data is a risk of its own: remove it when the test is done.

**Pitfalls**

- ⚠️ With the roles missing, the restore still loads all rows and every checksum matches, but owners become `postgres`, grants are missing and PUBLIC can connect. **Matching data does not prove a correct restore.**
- ⚠️ Recent `pg_dump`/`pg_dumpall` versions (from 2025 on) write `\restrict` and `\unrestrict` lines into plain SQL files. These are `psql` commands; pgAdmin's Query Tool cannot run them. Remove them, or run the file with `psql`.
- ⚠️ The globals file contains `CREATE ROLE postgres` and the old server's `postgres` password hash. On a new server the first line fails, and the second one changes its superuser password. Decide on purpose; in this lab both lines were removed.
- ⚠️ pgAdmin runs a file as one batch: a single error means **nothing** in it was applied.

<details>
<summary>Check yourself</summary>

1. On a new server you restore the backup first and the globals second. Who owns the schema `app`?
   → `postgres`, the user who ran the restore.
2. In that wrong order, do the checksums in `06_validate_recovery.sql` still match?
   → Yes. The rows are the same; only ownership and privileges are wrong.
3. Why could step r8 not simply use `--create`?
   → A database named `shop_recovery` already existed on the same server.

</details>

---

## 9. Backup policy and runbook

**Files:** [`docs/BACKUP_POLICY.md`](BACKUP_POLICY.md), [`docs/RECOVERY_RUNBOOK.md`](RECOVERY_RUNBOOK.md)

**Key points**

- A **backup policy** answers: what is backed up, how often, where it is kept, for how long, who is responsible and how it is tested. It also states the RPO and RTO targets.
- The backup frequency sets the **worst-case RPO**: with one backup a day, close to 24 hours of changes can be lost. A lucky incident shortly after a backup does not change that.
- **3-2-1 rule:** 3 copies, on 2 kinds of storage, 1 in another location. A backup on the same disk as the database is not protection against losing that disk.
- **Retention** (how long copies are kept) matters because some damage is noticed late: a bad `UPDATE` found after three days needs a backup older than three days.
- A **runbook** turns knowledge into steps someone else can follow at 03:00. The measured RTO was 28 minutes, and the restore took less than one second of that; a runbook shortens the human part.
- Write the **limitations** down honestly: manual backups, one copy, no PITR, no encryption. Knowing them is part of the job.

**Pitfalls**

- ⚠️ A policy that is never tested is a wish. Schedule test restores and record their times and results.
- ⚠️ When the RPO must be minutes, not hours, daily `pg_dump` cannot meet it. That needs WAL archiving and point-in-time recovery.
- ⚠️ After a recovery, take a **new backup** at once: the old one does not contain salvaged rows or the moved sequences.

<details>
<summary>Check yourself</summary>

1. Backups run every night at 02:00. What is the worst-case data loss?
   → Almost 24 hours: an incident just before the next backup loses everything since the last one.
2. A wrong `UPDATE` is noticed after 10 days. Backups are kept for 7 days. Can the data be recovered from backups?
   → No. Every kept backup already contains the wrong values; the retention was too short.
3. The business asks for an RPO of 5 minutes. Is a daily `pg_dump` enough?
   → No. That needs WAL archiving with point-in-time recovery (or replication).

</details>
