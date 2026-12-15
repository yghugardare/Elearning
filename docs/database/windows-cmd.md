# PostgreSQL 18 and pgAdmin from Windows Command Prompt

Both setups store persistent data on your computer. Use **one** of them. The choice of CMD or PowerShell only affects the commands you type.

| | A. Existing Windows service (recommended) | B. Separate PostgreSQL instance |
| --- | --- | --- |
| Address | `127.0.0.1:5432` | `127.0.0.1:55432` |
| What you create | A login and database on the running server | A second server with its own data directory, then a login and database |
| Administrator | Existing `postgres` password | New `postgres` password chosen during initialization |
| Startup | Windows manages the service | Start it after each reboot with `pg_ctl` |
| Best fit | Learning Prisma and inspecting data in pgAdmin | Independent server settings or experimenting without changing the existing instance |

A [PostgreSQL cluster](https://www.postgresql.org/docs/18/manage-ag-overview.html) holds several databases. Each database has its own schemas and tables. Roles and server settings are shared within a cluster. pgAdmin connects to either server. Registering a connection in pgAdmin only saves the connection details.

Open **Command Prompt**. Run one command at a time in the same window so the variables stay set. Stop if a command fails. The examples assume the PostgreSQL 18 command-line tools are on your PATH.

## 1. Choose A or B

### A. Use the existing service

```bat
set "LMS_PORT=5432"
sc query postgresql-x64-18
pg_isready -h 127.0.0.1 -p %LMS_PORT%
```

If the service is stopped, run `net start postgresql-x64-18` in an administrator CMD and repeat the check. If it says `accepting connections`, **skip B and continue to step 2**. The administrator password is the one chosen when installing PostgreSQL. A pgAdmin master password, if configured, is a separate password.

### B. Start a separate instance

Use a regular CMD window. Check the directory and port before initializing anything.

```bat
set "LMS_PORT=55432"
set "LMS_DATA=%LOCALAPPDATA%\elearning\postgres18"
if exist "%LMS_DATA%" echo Directory already exists. Check it before proceeding.
netstat -ano -p tcp | findstr /C:":55432 "
```

If the folder exists, check whether this instance is already initialized. If the port is occupied, choose a free port and update both the CMD variable and the connection settings. Run [initdb](https://www.postgresql.org/docs/18/app-initdb.html) **only once**, for a new directory. Choose and confirm a new administrator password.

```bat
initdb -D "%LMS_DATA%" -U postgres -W -A scram-sha-256 -E UTF8 --locale=C
```

Start the instance. After a reboot, repeat the two `set` commands and this block.

```bat
pg_ctl -D "%LMS_DATA%" -l "%LMS_DATA%\server.log" -o "-h 127.0.0.1 -p %LMS_PORT%" -w start
pg_isready -h 127.0.0.1 -p %LMS_PORT%
```

To stop this instance later, use `pg_ctl -D "%LMS_DATA%" -m fast -w stop`. See [pg_ctl](https://www.postgresql.org/docs/18/app-pg-ctl.html) for server controls.

## 2. Create the LMS login and database once

Check which port you selected. Verify that the names are available before creating anything on an existing server.

```bat
echo %LMS_PORT%
psql -X -h 127.0.0.1 -p %LMS_PORT% -U postgres -d postgres -W -c "SELECT rolname FROM pg_roles WHERE rolname='lms_user'" -c "SELECT datname FROM pg_database WHERE datname='elearning'"
```

Enter the existing administrator password for the chosen instance. For a fresh setup both queries should return zero rows. If a name is taken, verify ownership before reusing it or choose a new name consistently. Keep other projects' roles and databases intact.

```bat
createuser -h 127.0.0.1 -p %LMS_PORT% -U postgres -W -P --no-superuser --no-createrole --no-createdb lms_user
createdb -h 127.0.0.1 -p %LMS_PORT% -U postgres -W -O lms_user elearning
```

- **Password for new role** and its confirmation ask for a new password for `lms_user`. Save it privately.
- **Password for user postgres** asks for the administrator password. CMD hides characters as you type.
- [createuser](https://www.postgresql.org/docs/18/app-createuser.html) creates the login. [createdb](https://www.postgresql.org/docs/18/app-createdb.html) makes it the owner of `elearning`.

Verify the result using the new **lms_user** password.

```bat
psql -X -h 127.0.0.1 -p %LMS_PORT% -U lms_user -d elearning -W -c "SELECT current_user, current_database(), inet_server_port()"
```

Expect `lms_user`, `elearning` and your selected port.

## 3. Point Prisma at this database

Run from the repository root. If CMD reports a preexisting DATABASE_URL, confirm its destination before applying migrations because the shell variable takes priority.

```bat
if defined DATABASE_URL echo DATABASE_URL is already set in this shell.
if not exist .env copy .env.example .env
git check-ignore .env
notepad .env
```

For **A**, replace the example port with **5432**. For **B**, keep **55432**. Save just the matching URL in the editor, replacing `CHANGE_ME` with the **lms_user** password. Percent-encode reserved characters in the password portion of the URL, for example `%40` for `@` and `%23` for `#`. Use the original password in pgAdmin.

```dotenv
DATABASE_URL="postgresql://lms_user:CHANGE_ME@127.0.0.1:5432/elearning"
```

Keep the full URL in the ignored `.env` only. Restart the Next.js dev server if it was running. You can pause here and ask the agent to finish the migration without sending any passwords.

## 4. Create the tables

After confirming the target database, run these commands from the repository root.

```bat
pnpm db:deploy
pnpm db:status
pnpm db:generate
```

The first command applies the committed migrations. The second checks migration history. The third regenerates the TypeScript client. This setup needs no cluster-wide database creation privilege. Future `pnpm db:migrate` sessions that author new migrations require a separate [shadow database](https://www.prisma.io/docs/orm/prisma-migrate/understanding-prisma-migrate/shadow-database) or a development role with `CREATEDB`.

## 5. Inspect the result in pgAdmin

For A, expand your existing PostgreSQL 18 connection and refresh **Databases**. For either setup you can also right-click **Servers → Register → Server** and connect as the application user. The [server dialog](https://www.pgadmin.org/docs/pgadmin4/latest/server_dialog.html) takes these values.

| Field | Value |
| --- | --- |
| General → Name | LMS Local |
| Connection → Host name/address | `127.0.0.1` |
| Port | `5432` for A or `55432` for B |
| Maintenance database | `elearning` |
| Username | `lms_user` |
| Password | The original LMS login password |

Expand **Databases → elearning → Schemas → public → Tables**. Refresh the Tables node. The initial migrations create 22 LMS tables, plus Prisma's `_prisma_migrations` history. Right-click a table and choose [View/Edit Data → All Rows](https://www.pgadmin.org/docs/pgadmin4/latest/editgrid.html). Refresh the grid after the application commits new data.

**What should I see?** The migration history has records immediately. Application tables start empty. `pnpm db:test` uses memory and `pnpm db:test:local` rolls back its test rows. Run `pnpm db:seed` in CMD to persist the example courses, users and activity. Open [explore.sql](explore.sql) in the Query Tool and highlight one query at a time to follow the relationships.

Open the **Query Tool** on `elearning` and run these queries separately to check the connection and see the migration history.

```sql
SELECT current_database(), current_user, inet_server_port();

SELECT migration_name, finished_at
FROM "_prisma_migrations"
ORDER BY started_at;
```

**Optional practice** — To see one persistent record before the app has a UI, run this in the Query Tool on your local LMS database. It adds a single example category and skips an existing category with the same name.

```sql
INSERT INTO "Category" ("name") VALUES ('Web Development')
ON CONFLICT ("name") DO NOTHING;

SELECT id, name FROM "Category" ORDER BY name;
```

Commit if auto-commit is off. Refresh **Category → View/Edit Data → All Rows** to see the new record.
