# Recovery Runbook

🇬🇧 **English** | 🇹🇷 [Türkçe](RECOVERY_RUNBOOK.tr.md)

Step-by-step procedures for recovering `shop_recovery` from its backups. Every step was carried out in this lab; the measured times are in the [results](../evidence/recovery-results.md). The backups themselves are described in the [backup policy](BACKUP_POLICY.md).

**Before you start, have at hand:**

- [ ] the latest database backup (`*.backup`) and its **start time**
- [ ] the matching globals file (`globals*.sql`)
- [ ] the reference values recorded at backup time (output of [`06_validate_recovery.sql`](../sql/06_validate_recovery.sql))
- [ ] a place to write down times: every step below says what to record

**Which scenario?**

| Situation | Scenario |
| --------- | -------- |
| The server runs, but data was deleted or damaged | [A](#scenario-a-data-loss-on-a-running-server) |
| The server, its disk or its volume is gone | [B](#scenario-b-the-whole-server-is-lost) |

---

## Scenario A: Data loss on a running server

Measured in this lab: 28 min 22 s from incident to verified recovery.

### A1. Stop the damage and record the time

1. Stop whatever is causing it: the script, the job, the application.
2. Keep the applications out of the damaged database, without deleting anything. In the `postgres` database:
   ```sql
   REVOKE CONNECT ON DATABASE shop_recovery FROM app_rw, app_ro;

   -- end the sessions that are still connected
   SELECT pg_terminate_backend(pid)
   FROM pg_stat_activity
   WHERE datname = 'shop_recovery' AND usename <> current_user;
   ```
3. **Record the incident time.** The RTO is measured from here.

⚠️ Do **not** drop, overwrite or "repair" the damaged database. It may hold rows that are not in the backup.

### A2. Find out what was lost

1. Pick the latest good backup and note its **start time**. Everything written after it is not in the backup.
2. In the damaged database, run [`06_validate_recovery.sql`](../sql/06_validate_recovery.sql) and compare it with the reference values. Row counts and checksums show which tables are affected.
3. Note the highest ids that still exist (`last id:` lines). Rows with ids above the backup's reference values were written after the backup.

### A3. Restore into a new database

1. In the `postgres` database, on its own:
   ```sql
   CREATE DATABASE shop_recovery_restored;
   ```
2. Right-click `shop_recovery_restored` → **Restore...** → Format *Custom or tar* → the backup file → **Restore**.
3. Record the start time and duration (pgAdmin *Processes*).

### A4. Fix what the restore does not bring back

1. In `shop_recovery_restored`, run [`09_after_restore_checks.sql`](../sql/09_after_restore_checks.sql). It runs `ANALYZE` (statistics are not in the dump) and compares the database privileges.
2. If `public_can_connect` is `true`, run [`10_fix_database_privileges.sql`](../sql/10_fix_database_privileges.sql) and run the check again until `same_as_original` is `true`.

### A5. Verify the data

1. In `shop_recovery_restored`, run [`06_validate_recovery.sql`](../sql/06_validate_recovery.sql).
2. Every value must match the reference values. If one does not, stop: the backup or the restore is not what you think it is.

### A6. Salvage and sequences

1. *(Optional)* Rows written after the backup that still exist in the damaged database can be copied over. One way: in the damaged database, create a table with those rows (`CREATE TABLE app.salvage_orders AS SELECT * FROM app.orders WHERE id > <reference last id>;`), back up only that table, restore it into `shop_recovery_restored`, then:
   ```sql
   INSERT INTO app.orders OVERRIDING SYSTEM VALUE
   SELECT * FROM app.salvage_orders;
   DROP TABLE app.salvage_orders;
   ```
   `OVERRIDING SYSTEM VALUE` is needed because the ids are `GENERATED ALWAYS`.
2. **Move every sequence past the ids already handed out**, whether or not rows were salvaged. Take each `last_value` from `pg_sequences` in the **damaged** database and set it in the restored one, for example:
   ```sql
   SELECT setval('app.orders_id_seq', 100500);
   SELECT setval('app.order_items_id_seq', 251000);
   ```
   Otherwise new rows reuse ids that customers may already have seen.

### A7. Switch over

1. Disconnect every session from both databases, then in the `postgres` database:
   ```sql
   ALTER DATABASE shop_recovery RENAME TO shop_recovery_damaged;
   ALTER DATABASE shop_recovery_restored RENAME TO shop_recovery;
   ```
2. Check that the database privileges of the renamed database are still right ([`09_after_restore_checks.sql`](../sql/09_after_restore_checks.sql) compares against the name `shop_recovery`, so check `datacl` directly), then let the applications back in.
3. **Record the time.** This is the end of the RTO.
4. Keep `shop_recovery_damaged` until the incident review is closed, then drop it.

### A8. Afterwards

- Write down: incident time, backup start time, rows lost (RPO), total recovery time (RTO) and what took the longest.
- Take a new backup of the recovered database right away: the old backup does not contain the salvaged rows or the new sequence positions.
- Ask why it happened and what would prevent it (a `WHERE` check, a guard on the database name, a transaction with a row-count check).

---

## Scenario B: The whole server is lost

Measured in this lab: restore 0.72 s on an empty second server; all checks passed.

### B1. Prepare a new server

1. Start a new, empty PostgreSQL server of the **same or a newer major version** (here: PostgreSQL 18).
2. Register it in pgAdmin and connect as `postgres`.
3. Record the time.

### B2. Roles first

1. Open the globals file in the Query Tool of the new server's `postgres` database. Do not take screenshots: it contains password hashes.
2. Remove these lines in the editor (do not save the file):
   - `\restrict ...` and `\unrestrict ...`: `psql` commands that the Query Tool cannot run
   - `CREATE ROLE postgres;`: the role already exists; one error stops the whole file
   - `ALTER ROLE postgres WITH ... PASSWORD ...`: it would replace the new server's superuser password
3. Run the file (F5). It must finish without errors.

### B3. Then the database

1. Right-click the new server's `postgres` database → **Restore...** → the backup file.
2. Turn on **Include CREATE DATABASE statement** (`--create`). The restore then creates `shop_recovery` with its stored database privileges.
3. Run it, record the duration, refresh *Databases*.

### B4. Verify security and data

1. In `shop_recovery`, run [`11_check_new_server.sql`](../sql/11_check_new_server.sql): no role `MISSING`, `PUBLIC can connect` is `false`, `0` tables not owned by `shop_owner`.
2. Run [`06_validate_recovery.sql`](../sql/06_validate_recovery.sql): every value must match the reference values.
3. Run `ANALYZE;` and move the sequences if needed, as in [A6](#a6-salvage-and-sequences).

### B5. Switch over and clean up

1. Point the applications at the new server and record the time (end of the RTO).
2. Take a new backup and a new globals file from the new server.
3. Remove every temporary server or copy that holds the data.

---

## Pitfalls checklist

| ✔ | Check | Why |
| - | ----- | --- |
| ☐ | Damaged database kept, not overwritten | It may hold rows that are not in the backup |
| ☐ | Globals restored **before** the database | Otherwise owners and grants fail, while the checksums still match |
| ☐ | Database privileges compared with the original | A restore into a database you created leaves `CONNECT` open to PUBLIC |
| ☐ | `ANALYZE` after the restore | Planner statistics are not in the dump |
| ☐ | All 12 reference values match | "Restore finished without errors" proves nothing on its own |
| ☐ | Sequences moved past the lost ids | Restored sequences start again from the backup position |
| ☐ | New backup taken after the recovery | The old backup does not contain the recovered state |
| ☐ | Times recorded at each step | RPO and RTO are measured, not guessed |
