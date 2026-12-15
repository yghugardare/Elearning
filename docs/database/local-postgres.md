# PostgreSQL 18 for local LMS development on Windows

Prefer Command Prompt or want to reuse the existing service on 5432? Follow the [CMD and pgAdmin guide](windows-cmd.md) instead. Both guides cover local development. This PowerShell walkthrough uses a separate instance and grants the development role permission to create shadow databases.

**For later setup.** This guide creates an isolated PostgreSQL instance on `127.0.0.1:55432`. The existing Windows service on 5432 can keep running. All commands are for PowerShell from the repository root. Run them as your usual Windows user.

Want to review the PR first? Run `pnpm db:validate`, `pnpm db:generate` and `pnpm db:test`. The last command replays both SQL migrations in a disposable in-memory PGlite engine, runs the tests and discards the database. These commands work without a connection string.

## 1. Initialize the isolated instance once

Check that the tools are from PostgreSQL 18 and the proposed port is available.

```powershell
Get-Command initdb, pg_ctl, psql
initdb --version
$pgData = Join-Path $env:LOCALAPPDATA 'elearning\postgres18'
Test-Path $pgData
Get-NetTCPConnection -State Listen -LocalPort 55432 -ErrorAction SilentlyContinue
```

If the directory exists, check whether it already contains your instance before proceeding. If the port command lists a listener, choose another unused port and substitute it throughout this guide and `.env`. For a new instance, expect `False` and no listener.

```powershell
initdb -D "$pgData" -U postgres -W -A scram-sha-256 -E UTF8 --locale=C
```

[initdb](https://www.postgresql.org/docs/18/app-initdb.html) asks you to create and confirm the **postgres administrator password** for this new instance. Save it in a password manager. The existing 5432 service has its own credentials.

## 2. Start the server now and after a reboot

```powershell
$pgData = Join-Path $env:LOCALAPPDATA 'elearning\postgres18'
$pgLog = Join-Path $pgData 'server.log'
pg_ctl -D "$pgData" -l "$pgLog" -o "-h 127.0.0.1 -p 55432" -w start
pg_isready -h 127.0.0.1 -p 55432
```

Look for `accepting connections`. Starting the server uses the Windows account that owns the data directory. Password prompts occur when a database user connects. If startup fails, inspect `Get-Content -LiteralPath $pgLog -Tail 30`. See the [pg_ctl reference](https://www.postgresql.org/docs/18/app-pg-ctl.html).

## 3. Create a development login and database once

Connect as the administrator. Enter the password from step 1 at the prompt.

```powershell
psql -X -h 127.0.0.1 -p 55432 -U postgres -d postgres -W
```

At the `postgres=#` prompt, run the following lines one at a time. The [\password command](https://www.postgresql.org/docs/18/app-psql.html) prompts twice for a **new, different password for lms_user**. Use a password manager to generate a long random value. Letters and digits alone simplify URL entry.

```sql
CREATE ROLE lms_user LOGIN NOSUPERUSER NOCREATEROLE CREATEDB;
\password lms_user
CREATE DATABASE elearning OWNER lms_user;
\q
```

The local role has `CREATEDB` so Prisma Migrate can create its temporary [shadow database](https://www.prisma.io/docs/orm/prisma-migrate/understanding-prisma-migrate/shadow-database) during future development. A production application would use separate, restricted runtime credentials.

Back in PowerShell, use the **lms_user** password to verify the connection.

```powershell
psql -X -h 127.0.0.1 -p 55432 -U lms_user -d elearning -W -c "SELECT current_user, current_database(), inet_server_port()"
```

Expected values are `lms_user`, `elearning` and `55432`.

## 4. Configure the project privately

```powershell
if (-not (Test-Path -LiteralPath .env)) { Copy-Item -LiteralPath .env.example -Destination .env }
git check-ignore .env
```

Open `.env` in your editor. Set this line with the **lms_user** password in place of `CHANGE_ME`. Percent-encode reserved characters in the password component only. For example, use `%40` for `@` and `%23` for `#`.

```dotenv
DATABASE_URL="postgresql://lms_user:CHANGE_ME@127.0.0.1:55432/elearning"
```

Keep the real value in `.env`. Leave `.env.example` as a placeholder. Avoid posting the URL in chat, PRs or terminal commands. Check for a preexisting shell override with `Test-Path Env:DATABASE_URL`. If true, confirm its destination before running migrations. Restart a running Next.js dev server after changing the connection.

**Handoff point.** To have the agent finish, say “The local LMS .env is ready.” The remaining commands below are also provided for independent study.

## 5. Apply the committed migrations and verify

Run these only after confirming the destination is your new LMS database.

```powershell
pnpm db:deploy
pnpm db:status
pnpm db:generate
pnpm db:test:local
pnpm exec prisma migrate diff --from-config-datasource --to-schema prisma --exit-code
```

Expect an up-to-date migration history, a successful rollback-only test and an empty schema diff. The diff checks Prisma-visible objects. The SQL tests exercise extra rules such as quiz gating and payment splits. Use `pnpm db:studio` to inspect data. Use `pnpm db:migrate --name describe_the_change` when designing a future migration. Keep the reviewed SQL files in Git.

## Everyday use

Repeat step 2 when the instance is stopped. Reuse the same credentials and directory. When finished, stop only this instance with [pg_ctl](https://www.postgresql.org/docs/18/app-pg-ctl.html).

```powershell
$pgData = Join-Path $env:LOCALAPPDATA 'elearning\postgres18'
pg_ctl -D "$pgData" status
pg_ctl -D "$pgData" -m fast -w stop
```
