# E-learning

Install dependencies and start the development server:

```sh
pnpm install
pnpm db:generate
pnpm dev
```

Open [http://localhost:3000](http://localhost:3000).

## Database

Run `pnpm db:validate` to check the Prisma schema and `pnpm db:test` to replay migrations in memory. Both work without a PostgreSQL service or credentials.

For persistent storage, follow the [Windows PostgreSQL 18 guide](docs/database/local-postgres.md). It covers passwords, startup, first migration, testing and shutdown. Keep the local `.env` private.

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
