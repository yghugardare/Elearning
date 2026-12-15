# LMS low-level design

The [product requirements](../requirements/product-requirements.md) define the business rules and the [user flows](../requirements/user-flows.md) show the intended outcomes. This document explains the relationships behind them. See the [database design](../database/design.md) for implemented constraints and the [codebase guide](internal-architecture.md) for where future operations belong. API examples below are proposals.

## Start with one account and three courses

Suppose Mira buys SQL, teaches React and assists with Python. Her SQL enrollment gives her a progress record. Her React teaching assignment lets her edit that course. Her Python assignment lets her reply as a TA there. Checking only a global `User.role` would lose these distinctions.

| Relationship | Rule to preserve |
| --- | --- |
| User → PlatformRole | Assign platform administration at the account level. A platform grant alone should never give someone a course teaching badge or a share of its earnings. |
| User → TeachingAssignment ← Course | A course can have many instructors and TAs. All its instructors have the same permissions. Keep the creator ID for attribution only. Resolve teaching rights using the current user and course. |
| User → Enrollment ← Course | Keep one active enrollment per learner and course. Teaching access alone should never add someone to completion statistics. |
| Course → Section → Lesson | Store sibling order explicitly. An edit must preserve a deterministic order within each parent. |
| Lesson → Content | Each lesson has one type. Validate exactly one corresponding payload before publication. Video uses an upload or YouTube URL, reading uses a document, and a quiz contains questions and options. |
| Lesson → Resource | A lesson can have many attachments regardless of its primary content. Store a resource reference and its display metadata. |
| Enrollment → LessonProgress ← Lesson | One progress record per enrollment and lesson. Verify that the enrollment and lesson refer to the same course. |
| Course → Question → Reply | The question can reference a lesson in that course. A reply may reference a parent reply within that question. Validate mentions against the course team. |

### Equal instructor permissions under concurrent edits

Two instructors might each try to leave a course at the same time. Both could see two active instructors and proceed, leaving none. We propose keeping at least one instructor on an active course. Serialize team changes per course in a transaction, then recheck the actor's rights and remaining instructor count before saving. Test both requests together. Either instructor may leave first, but the second request should fail if the other has left.

Any verified user can teach. Creating a course also assigns its first instructor. Split each paid sale equally among the instructors at the time of sale. Persist the allocations so later staff changes cannot rewrite historical earnings. Free courses grant enrollment without a payment record.

### Progress example

Use the board's two lesson states, **To do** and **Completed**. Derive each section's status for the current learner from its lessons. This avoids three independent values drifting apart.

| Completed lessons | Total lessons | Section status |
| --- | --- | --- |
| 0 | 3 | To do |
| 1 or 2 | 3 | In progress |
| 3 | 3 | Completed |

Videos and readings allow manual completion. A quiz requires a passing attempt. Test the boundary without rounding by comparing `correct * 100 >= total * passingPercent` for a nonempty quiz. A learner with three correct answers out of four qualifies at 75% and falls short at 76%.

Exclude empty sections from the calculation. Adding a lesson later can change an existing learner's completion status. Decide whether to preserve historical completions before implementing certificates or historical reports.

## Worked example — asking a question

Proposed endpoint `POST /api/courses/{courseId}/questions`. The body contains `text`, an optional `lessonId` and optional `mentionedUserIds`. Omitting the lesson creates a course-wide thread. The session identifies the author.

1. Validate the request shape and reject empty text. Check active learner access to the target course.
2. Resolve the optional lesson within that course. Deduplicate mentioned IDs and verify each is eligible for a staff mention there.
3. Create the question, mentions and in-app alerts in one database transaction. If a TA is already receiving the course alert, a mention should still produce only one inbox item for that question.
4. Return `201` with the question ID and display fields. Use `400` for malformed input, `401` for no session, `403` for denied course access and `404` when the lesson cannot be found in that course.

Enrolled students may reply to peers. Resolve the author's badge from the course assignment on the server. Students have no badge. Preserve the badge shown at posting time while checking current permissions for every new reply.

## Queries and failure tests

| Access pattern | Candidate constraint or index | Test |
| --- | --- | --- |
| Find a user's teaching assignment | Unique course and user pair if each person holds one staff role per course | A Python TA cannot answer as staff on SQL. |
| Load a learner's progress | Unique enrollment and lesson pair | Two simultaneous completion requests leave a single record. |
| Page through course questions | Course ID, creation time and ID as a stable tie-breaker | Two threads with the same timestamp appear once each across pages. |
| Process payment confirmation | Unique provider and event ID, plus a unique enrollment grant per purchase | Replaying an event or receiving a second success event for the same purchase never grants access twice. |

Verify indexes against real queries and PostgreSQL query plans after the first migration. For payments, record the verified payment result and grant access in one local transaction. Keep provider calls outside that transaction.

## Course retirement

Archive a retired course and exclude it from discovery and new enrollment. Existing purchasers can still open the curriculum. An enrollment check therefore differs from a catalog visibility check. Reserve permanent deletion for unused drafts.
