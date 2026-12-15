# Database decisions

Read the [ER diagrams](er-diagram.md) first. This is one PostgreSQL database with a single migration history. Each module owns its writes. Multi-module workflows can pass the same Prisma transaction client to each operation.

## Use the right record for each question

| Question | Source of truth | Why |
| --- | --- | --- |
| Can I start teaching? | Verified email on User | No instructor approval workflow. Check verification when creating a course or joining as an instructor. |
| Can I edit this course? | TeachingAssignment for this user and course | Instructors have equal rights. A TA can assist only on assigned courses. The creator ID records history. |
| Can I study an archived course? | Enrollment | Archive hides the listing and stops new sales. Existing access survives. Restrict hard deletion of referenced records. |
| Has this learner finished? | LessonProgress by enrollment and lesson | Store a row only for completion. Count rows against the curriculum for section status. |
| Did a quiz attempt pass? | Correct count, total and threshold recorded on that attempt | A new passing threshold applies to future attempts. Keep old results reproducible. |
| What did an instructor earn? | Earning by payment and instructor | Team changes leave historical amounts unchanged. |
| Who answered a question? | Reply author and badge at posting time | A learner can reply without receiving a staff badge. A later promotion leaves the original attribution intact. |

## What belongs in PostgreSQL?

- **Identity.** UUID keys stay stable when a learner changes an email or a course changes its slug. Save normalized email addresses. Use time zone aware timestamps for events. Choose authentication provider tables when implementing sign-in.
- **Membership.** A unique pair of course and user prevents two grants of the same kind. An enrollment and a teaching assignment are independent. Granting staff access must never create a student record.
- **Containment.** Carry the course ID through composite foreign keys. This small duplication prevents valid IDs from two unrelated courses being combined in one progress row. Apply the same idea to replies and their parent thread.
- **Curriculum.** Use a positive position unique within each parent. One lesson type determines the allowed content fields. A video has either an uploaded asset key or a YouTube URL. A reading has an asset key. A quiz has a passing percentage. Additional assets or links belong to Resource. The publication workflow checks that quizzes have questions, valid choices and answer keys.
- **Progress.** A check constraint can compare counts in one row. To validate completion against a different table, use a trigger and foreign keys. The server grades submitted choices. The database records the threshold from the quiz and checks the attempt belongs to this enrollment and lesson before allowing completion. Never accept a score from the browser.
- **Conversation.** A question with no lesson is course-wide. Staff badges derive from course assignments. The server checks enrollment or staff access before posting, resolves mentions and creates recipient notifications. A nullable parent supports nested replies.
- **Moderation.** Start with reports on courses, replies and reviews. Each report has one target. Administrative actions record an actor and a reason. Authorization to take those actions stays in the server layer.

## Money and access

Initial assumption — INR only. Store integer paise. A zero course price means free. The payment amount is a snapshot so a later price change cannot alter a receipt. Never store card details.

1. Free enrollment checks that the course is published and the price is zero. The enrollment has no payment.
2. Paid checkout creates a pending Payment. Only the server verifies a provider event and matches the reference, amount and currency. Keep network calls outside the database transaction.
3. In one transaction deduplicate the event, confirm the payment once and insert the enrollment. Its `enrollment_grant` trigger records the shares automatically. Unique provider event IDs handle redelivery. A unique enrollment per user and course plus the payment state handle a second success event with a different ID.
4. Divide equally in paise. For 10,000 paise and three instructors, allocate 3,334, 3,333 and 3,333. Resolve leftover paise in ascending instructor ID order for deterministic retries. TAs receive no share.

Selling and studying are separate operations. Only published courses accept new enrollments. An archived course still serves the curriculum to existing learners. A real checkout integration will need an explicit policy for refunds and payments still in flight during archival.

## Reads to test first

| Screen | Access path |
| --- | --- |
| My courses | Enrollments by user, newest first |
| Teaching dashboard | Assignments by user and course |
| Course player | Sections and lessons by parent and position, progress by enrollment |
| Q&A | Course or lesson, ordered by time with ID as a tie-breaker |
| Inbox | Recipient and read status, newest first |
| Earnings | Instructor and payment |

Inspect query plans on realistic data before adding more indexes. A unique constraint already creates an index. Avoid duplicating it for the same lookup.

## Migration discipline

The first migration defines the Prisma model. The second adds checks and triggers. Once created, a lesson keeps its type to protect progress history. Replace a lesson to change its type. Quiz thresholds are whole percentages from 1 to 100. Review scores use 1 to 5. These are initial product defaults.

The schema does not authorize a browser request. The upcoming service layer must verify course creation, validate access, grade submitted answers from the server's answer key and verify payment amounts with the provider. The database can check a score against the threshold, but it cannot authenticate the submitted answers or the payment provider.

Use reviewed migrations to reproduce the database. Keep SQL constraints and trigger functions alongside the generated table definitions. Prisma's data model cannot express all of them, so schema synchronization alone is insufficient. Test a fresh database, check schema drift and exercise the SQL rules after migrations. [Prisma's migration guide](https://www.prisma.io/docs/orm/prisma-migrate/workflows/customizing-migrations) and [PostgreSQL constraints](https://www.postgresql.org/docs/18/ddl-constraints.html) explain these boundaries.
