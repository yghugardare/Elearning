# LMS high-level design

**Working draft from the tldraw sketch and follow-up discussion.** We agreed on a modular monolith, a separate platform administrator, equal control for all instructors on a course and one primary type per lesson. Dashboard details and integrations remain proposals. See the [codebase guide](internal-architecture.md) for files and the [low-level design](lld.md) for rules to test.

## What the board describes

| Journey | What someone can do |
| --- | --- |
| Join and explore | Register with full name, email and password, verify the email, or use social sign-in. Search for courses, filter by category and see ratings and feedback. |
| Enroll and learn | Join free courses directly or purchase paid courses via UPI, net banking or card. Open enrolled courses, complete lessons and rate a course. The learner dashboard also shows reply notifications and learning suggestions. |
| Teach | Any verified user can teach. All course instructors have equal control, share earnings equally, manage staff and answer with an instructor badge. Archiving a course stops new sales and preserves purchased access. |
| Assist | Access assigned courses, receive question alerts and answer with a TA badge. The TA sees a limited teaching dashboard. |
| Ask for help | Ask about the course or a specific lesson, mention staff with `@` and follow nested replies. Students may answer each other without a staff badge. Staff see new questions and learners see staff replies. |
| Administer the platform | Use a separate dashboard for site-wide responsibilities. Proposed actions are listed below. |

A course contains ordered sections, each containing ordered lessons. Each lesson is a video (upload or YouTube), reading material or a quiz with single-choice or multiple-choice questions. Any of the three types can also have several resources, including links, images, PDFs and ZIP files.

Learners manually mark videos and readings complete. A quiz requires a score at or above its configured passing percentage. Record completion per learner and derive section status from those records.

## One application, separate responsibilities

```mermaid
flowchart TB
    B[Browser] -->|Page request| P
    B -->|Interactive request| R
    subgraph N[Next.js application]
        P[Server Components] -->|Read| M[Module operations]
        R[Route Handlers] -->|Read or write| M
        M --> D[Prisma]
    end
    D --> DB[(Local PostgreSQL)]
    M -.-> Pay[Payment provider TBD]
    Pay -.->|Payment event| R
    M -.-> Media[Media storage TBD]
```

The application deploys as one unit. Modules communicate through TypeScript functions. They share a database, so a confirmed purchase and the corresponding enrollment can commit together. The trade-off is that all modules release together and developers must maintain the boundaries in code.

| Module | Decisions and records it owns |
| --- | --- |
| Identity | Who signed in, account details, verified email, session state and platform administrator grants. |
| Courses | What is offered, categories, teaching team, curriculum order, quiz definitions and resource references. |
| Learning | Who has learner access, quiz attempts and individual progress. |
| Commerce | Orders, payment attempts, provider references and instructor earnings. A purchase and an enrollment answer different questions. |
| Discussions | Questions, thread structure, mentions and the badge attached to a reply. |
| Notifications | Who needs an alert and whether they have read it. |
| Reviews | Course ratings, feedback and eligibility to review. |
| Moderation | Proposed reports, review decisions and the history of administrative actions. |

Dashboards combine authorized results from these modules. A learner's progress belongs to learning even when an instructor views a completion report.

## Teaching dashboard proposal

Start with a course switcher and an **unanswered questions** queue. A TA can find the lesson, read the thread and respond without seeing financial data. An instructor can also identify lessons where learners struggle, then open the relevant lesson to improve it.

| View | First useful action | Suggested visibility |
| --- | --- | --- |
| Inbox | Filter by course, lesson, unanswered questions or direct mentions. | Assigned staff |
| Curriculum | Create, reorder and preview lessons. Review publication status. | All course instructors |
| Students | Look up enrollments and completion by learner. | All course instructors |
| Insights | Compare completion by section with feedback and question volume. | All course instructors |
| Team | Add instructors and assign TAs. | All course instructors |
| Earnings | Inspect course sales and the signed-in instructor's payouts. | All course instructors |

Udemy's [course management options](https://support.udemy.com/hc/en-us/sections/206457387-Course-Organization), [student reports](https://support.udemy.com/hc/en-us/articles/360007994313-Performance-Students-Page) and [course Q&A](https://support.udemy.com/hc/en-us/articles/229233387-How-to-Ask-a-Question-About-a-Course-You-re-Taking) informed these views. Equal instructor permissions are a decision specific to this LMS.

## Platform admin dashboard proposal

Start with work that crosses course boundaries. Moodle's [account management](https://docs.moodle.org/en/Managing_accounts) and [site activity logs](https://docs.moodle.org/en/Logs) are useful references.

1. **Reports** — Review flagged courses, replies or reviews. Record a reason for each decision.
2. **Account support** — Find a user and investigate an enrollment or account issue. Show only fields needed for that task.
3. **Audit history** — Look up who changed a course's visibility or an account's status, when and why.

For example, if a student pays but cannot open a course, support should see the verified payment status beside the enrollment status. The admin screen can call commerce and learning to investigate the discrepancy. Avoid direct table edits from the dashboard.

## Growth and failure boundaries

- **Delayed payments.** Show a pending purchase until the server verifies success. A repeated confirmation must produce one enrollment. A provider outage should leave existing learners able to study.
- **Media.** Keep file references in PostgreSQL. Decide on storage after defining upload sizes, private playback and download policies. A failed video request should leave lesson text and Q&A usable.
- **Reporting.** Start with queries on the local database. Measure latency and query plans before adding summaries or background jobs. There is no traffic estimate yet.
- **Future AI.** A possible first use is suggesting replies for staff review. Give that use case a narrow input and output if it becomes real. A Python service is an option if its runtime or workload justifies another deployment. Support staff must still be able to reply if suggestions fail.
