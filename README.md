# E-learning

Start with the [product requirements](docs/requirements/product-requirements.md) for the business rules and roles. Then follow the [user flows](docs/requirements/user-flows.md) to see how the example learners and teaching team use the system.

## Local development

Install dependencies and start the development server:

```sh
pnpm install
pnpm db:generate
pnpm dev
```

Open [http://localhost:3000](http://localhost:3000).

## Database

Run `pnpm db:validate` to check the Prisma schema and `pnpm db:test` to replay migrations in memory. Both work without a PostgreSQL service or credentials.

For persistent storage, start with the [Windows CMD and pgAdmin guide](docs/database/windows-cmd.md). It covers the existing service on port 5432 and a separate instance on 55432. The [PowerShell guide](docs/database/local-postgres.md) covers the separate instance. Keep the local `.env` private.

After applying migrations to the local `elearning` database, run `pnpm db:seed` for a fictional course marketplace. Open [the example queries](docs/database/explore.sql) in pgAdmin's Query Tool and run one selection at a time. The seed is a single transaction. Rerunning it skips the existing scenario, preserving local edits. Payment references and media keys are examples.

## Architecture and data model

- [High-level design](docs/architecture/hld.md) covers user journeys, modules and dashboards.
- [Low-level design](docs/architecture/lld.md) works through relationships, rules and failure cases.
- [Codebase guide](docs/architecture/internal-architecture.md) maps the proposed folders and traces a question from the UI to the database.
- [Entity relationship diagrams](docs/database/er-diagram.md) follow one learner across six views of the LMS.
- [Database design](docs/database/design.md) explains integrity, access, grading and equal revenue splits.

## Contributing

Use Conventional Commit messages such as `feat: add course search` or
`fix: restore lesson progress`. Git checks the message before creating the commit.
Describe the change itself and omit assistant attribution.
