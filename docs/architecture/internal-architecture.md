# How the LMS codebase fits together

**Implementation map.** The repository contains a minimal Next.js app, the Prisma data model and a server-only database client. Feature routes and modules below are proposed. The [high-level design](hld.md) covers workflows and module ownership. The [low-level design](lld.md) covers data rules and tests.

## Where to put a change

Keep the existing root `app/` and `@/*` alias. Organize routes by what people visit and modules by the business rules they own. For example, a learner, an instructor and a TA may all open the same question. All three screens should call the same discussion code to decide who can reply.

### Proposed layout

```text
app/
  layout.tsx                                      Root document and global styles
  globals.css                                     Tailwind entry point and shared theme
  page.tsx                                        Home page
  (catalog)/courses/[courseId]/page.tsx           Public course details
  (learner)/dashboard/page.tsx                    Enrollments, progress and reply alerts
  (learner)/learn/[courseId]/[lessonId]/page.tsx  Lesson player and questions
  (teaching)/teach/layout.tsx                     Shared teaching navigation
  (teaching)/teach/[courseId]/page.tsx            Course workspace for authorized staff
  (platform)/admin/page.tsx                       Site-wide reports, support and audit history
  api/courses/[courseId]/questions/route.ts       HTTP endpoint for listing and asking questions
modules/
  identity/                                       Accounts, sessions and platform roles
  courses/                                        Catalog, curriculum and teaching assignments
  learning/                                       Enrollment, attempts and progress
  discussions/                                    Questions, replies and mentions
  notifications/                                  Recipient inboxes and read status
  reviews/                                        Ratings and written feedback
  commerce/                                       Purchases, payment records and earnings
  moderation/                                     Reports and administrative decisions
components/ui/                                    Shared shadcn/ui primitives
lib/server/db.ts                                  Server-only Prisma client setup
prisma.config.ts                                  CLI schema, migration and connection settings
prisma/
  schema.prisma                                   PostgreSQL provider and client generator
  identity.prisma                                 Accounts and platform privileges
  courses.prisma                                  Teaching assignments, content and quiz definitions
  learning.prisma                                 Enrollment, progress, quiz results and reviews
  commerce.prisma                                 Payments, callbacks and earnings
  discussions.prisma                              Questions, replies, mentions and notifications
  moderation.prisma                               Reports and decisions
  migrations/                                     Versioned SQL, including PostgreSQL-specific rules
  seed.ts                                         Local demo transaction, sales and progress
  seed/catalog.ts                                 Fictional people, course materials and quiz
  seed/discussions.ts                             Peer replies, badges, inboxes and moderation
generated/prisma/                                 Local generated client, ignored by Git
public/                                           Public assets such as logos
tests/integration/                                API and database behavior across modules
tests/e2e/                                        Browser journeys across screens
docs/architecture/
  hld.md                                          System boundaries, users and workflows
  lld.md                                          Rules, relationships and failure cases
  internal-architecture.md                        This guide to files and dependencies
```

Add folders as their first use cases arrive. Parenthesized [route groups](https://nextjs.org/docs/app/getting-started/project-structure) organize layouts without contributing URL segments. The teaching example resolves to `/teach/[courseId]`. Each server operation still checks the viewer's access to that course.

Server operations use `getDb()` from `@/lib/server/db`. The first call creates a Prisma client and the PostgreSQL pool. Importing the module alone needs no connection. Regenerate the client after editing the schema and keep generated files out of review.

### Inside one module

Start with a single operation and its tests. This example shows how the files grow once both the API and UI exist.

| File under `modules/discussions/` | Responsibility |
| --- | --- |
| `contracts.ts` | Input validation and public response shapes safe to import in the browser. |
| `server.ts` | Explicit server-only entry point for callers outside the module. Expose only supported operations. |
| `server/ask-question.ts` | Check course access, validate the lesson and mentions, then save the question and arrange notifications. |
| `server/list-questions.ts` | Check read access, paginate threads and select only fields the viewer may see. |
| `server/ask-question.test.ts` | Exercise rules such as rejecting a lesson from another course. |
| `components/question-form.tsx` | Interactive form, pending state, errors and accessible feedback. |
| `client/use-ask-question.ts` | TanStack Query mutation that calls the endpoint and refreshes affected lists. |

Keep a simple query beside the operation using it. Extract a query helper when multiple operations need it. A module may use Prisma for its own records. To change another module's records, call that module's operations. A shared database makes local transactions possible, while these import rules keep ownership visible in reviews.

## Trace a question from the browser

1. The form submits the text, optional lesson and mentions through the mutation hook. The browser cannot choose the author or staff badge.
2. The Route Handler resolves the session through `identity`, parses the request with `contracts.ts` and calls `discussions/server.ts`. It translates the outcome into HTTP.
3. The operation asks `courses` which course owns the lesson and `learning` whether the learner has access. The owning modules expose functions for these checks. They never import the HTTP handler.
4. The operation saves the question with its mentions and calls `notifications` to record inbox entries in the same transaction. The response contains only the new question's public fields.
5. The hook refreshes the relevant course and lesson lists. A teaching inbox reads the same question by ID. The two dashboards need no separate copies of the discussion.

Mark server entry points and sensitive dependencies with [`server-only`](https://nextjs.org/docs/app/guides/data-security). Keep client hooks and server exports in separate files. A page that needs the initial list can [call the server operation directly](https://nextjs.org/docs/app/guides/backend-for-frontend), avoiding an HTTP round trip to its own application.

## Frontend decisions

| Concern | Starting rule |
| --- | --- |
| Page composition | Use Server Components for initial reads. Place [`use client`](https://react.dev/reference/rsc/use-client) at interactive boundaries such as forms, quiz controls and the player. |
| Public and personalized data | With [Cache Components and PPR](https://nextjs.org/docs/app/getting-started/caching), render a public course summary in the shell when possible. Stream the viewer's enrollment and progress behind Suspense. Keep protected files and private data out of shared caches and `public/`. |
| Freshness | If caching published summaries, key by course ID, choose a finite lifetime and invalidate the course tag on edits or withdrawal. Check lesson access on each protected request. A stale summary must never grant access. |
| Browser data | Use TanStack Query for interactive lists and mutations. Include viewer and course scope in private query keys and clear private results on account changes. Refresh the server-rendered view separately when a write affects it. |
| UI state | Keep shareable search and category filters in the URL. Use React state for a single form or dialog. Introduce Zustand only for shared client preferences such as player controls across lessons. |

## Reading the rest of the repository

- `next.config.ts` holds Next.js behavior. `tsconfig.json` defines TypeScript checks and path aliases. `eslint.config.mjs` defines lint rules.
- `package.json` lists scripts and packages. `pnpm-lock.yaml` pins resolved versions. `pnpm-workspace.yaml` configures pnpm.
- `.husky/commit-msg` runs the commit check defined in `commitlint.config.mjs`. `.gitattributes` controls line endings and `.gitignore` excludes files from version control.
- `README.md` explains local setup. `AGENTS.md` records engineering and teaching conventions. `CLAUDE.md` imports those instructions.

Update the guide when an actual module boundary, import rule or folder changes. Document the decision in the same pull request as the change.
