# Product requirements for the learning marketplace

**Goal.** A person can learn from one course, teach another and help students in a third using the same account. Instructors can sell courses together, answer questions and see where learners struggle. A separate platform administrator handles issues that span courses.

This document captures the original tldraw sketch and the decisions made after reviewing it. Read [user flows](user-flows.md) next to see how the rules work together. The [high-level design](../architecture/hld.md) explains how the system supports them.

**Implementation status.** The current branch delivers a PostgreSQL data model, Prisma client, migrations, tests and example data. The screens and interactions below describe the intended product. Authentication, APIs, grading, checkout and the dashboards are still to be built.

## Whose permissions apply?

The learner dashboard follows the account. The teaching dashboard follows the selected course and the person's assignment there. The sketch called the latter the *admin dashboard*. We use **teaching dashboard** to distinguish it from **platform administration**.

| Capability | Enrolled learner | Assigned TA | Assigned instructor | Platform admin |
| --- | --- | --- | --- | --- |
| Study lessons and record personal progress | Yes | With enrollment | With enrollment | With enrollment |
| Open assigned content to support learners | — | Yes | Yes | — |
| Answer course questions | Peer reply | TA badge | Instructor badge | — |
| Receive new course question alerts | — | Yes | Yes | — |
| Manage curriculum, pricing and the teaching team | — | — | Yes | — |
| View the course roster, analytics and earnings | — | — | Yes | — |
| Rate a course and leave feedback | Yes | See open questions | See open questions | With enrollment |
| Review reports across courses | — | — | — | Proposed |

A dash means that role alone grants no such permission. Anyone with a verified account can create a new course. Editing an existing course requires an instructor assignment on that course. All its instructors have equal control, including those who joined after creation. The creator field records attribution.

**Example.** Mira Iyer can edit *React Forms That Work*, reply as a TA in *Automate CSV Reports with Python* and ask a learner's question in *SQL for Product Analytics*. Her React permissions do not carry over to SQL. [Inspect Mira's roles in pgAdmin](../database/explore.sql).

## Core requirements and acceptance criteria

The requirements below describe the agreed behavior. Each row includes an observable outcome to check when implementing the corresponding flow.

### 1. Account and discovery

| ID | Requirement | Acceptance example |
| --- | --- | --- |
| A1 | Support full name, email and password registration with email verification, plus OAuth sign-in. Any verified account can teach without a separate approval step. | An unverified account cannot join a teaching team as an instructor. After verification it can create a course. |
| A2 | Allow course search and category filtering. Show the course outline, instructors, price, ratings and written feedback. | A learner can distinguish a free course from a paid one before enrolling. Draft and archived courses are absent from the public catalog. |

### 2. Teaching and curriculum

| ID | Requirement | Acceptance example |
| --- | --- | --- |
| C1 | Instructors can create, edit, publish and retire courses, add co-instructors and assign multiple TAs. | Either instructor can update the course. A TA can access assigned material and answer questions but cannot change its price. |
| C2 | Each course has ordered sections and lessons. A lesson has exactly one primary type and may have several additional resources. | A video lesson can include a PDF, a ZIP file, an image and a link. A graded quiz is a separate lesson. |
| C3 | Support uploaded or YouTube videos, downloadable readings and quizzes with single-choice and multiple-choice questions. Each quiz has a passing percentage. | A quiz requires a threshold and answer keys. A learner sees choices without the answer key before grading. |
| C4 | Preserve purchased access when a course is removed from sale. | A prior buyer can reopen the archived workshop from the learner dashboard. A new visitor cannot buy it. |

### 3. Enrollment and earnings

| ID | Requirement | Acceptance example |
| --- | --- | --- |
| E1 | Let learners join free courses directly. Paid courses require confirmed payment. The sketch includes UPI, net banking and credit or debit cards. | Free enrollment creates no payment. A failed or pending payment grants no access. Repeated confirmation creates only one enrollment. |
| E2 | Divide earnings equally among instructors assigned at the time of sale. TAs receive no instructor share. | Three instructors split ₹1,499 into ₹499.67, ₹499.67 and ₹499.66. Changing staff afterward leaves those earnings intact. |

### 4. Learning and feedback

| ID | Requirement | Acceptance example |
| --- | --- | --- |
| L1 | Learners manually mark videos and readings complete. A quiz requires a score greater than or equal to the configured threshold. | At 75%, two correct answers out of four fail and three pass. Two out of three fails at 67% even if the displayed score rounds up. |
| L2 | Show each lesson as **To do** or **Completed**. For a nonempty section derive **To do**, **In progress** or **Completed** from that learner's lessons. | With three lessons, zero completed means to do, one or two means in progress and all three means completed. A peer's progress stays independent. |
| L3 | Allow enrolled learners to rate the course and leave written feedback. | The learner can revisit their review. Editing it preserves a single contribution to the course rating. |

### 5. Questions and notifications

| ID | Requirement | Acceptance example |
| --- | --- | --- |
| Q1 | Learners can ask a general course question or attach it to a lesson, mention course staff with `@` and reply to peers in nested threads. | A reply can have several children. A lesson from a different course or a parent from another thread is invalid. |
| Q2 | Identify staff responses by their course role. Peer replies have no staff badge. | A TA on the Python course who studies SQL posts an ordinary peer reply in SQL. |
| Q3 | Notify the teaching team of new questions and the asker of staff responses. | A directly mentioned TA receives one new-question alert. The learner can open the reply from their dashboard. |

## Dashboard scope

| Dashboard | Intended outcome | Proposed first screen |
| --- | --- | --- |
| Learner | Find enrolled courses, track progress, read replies and get learning suggestions. | Continue a course, then check unread replies. |
| Instructor | Manage courses and staff, see enrolled students, review completion rates, feedback and payment analytics. | Choose a course and inspect unanswered questions or lessons with low completion. |
| TA | Help students in assigned courses through a limited teaching view. | Filter the question inbox by course, lesson or direct mention. |
| Platform administrator | Handle platform-wide work independently of the teaching team. | Investigate flagged content or access issues and record decisions. |

The separate platform administrator role is confirmed. Its exact powers, moderation workflow and dashboard layout are proposals. For example, an administrator could compare a confirmed payment with the student's enrollment while investigating a support request. The role itself grants no teaching badge or revenue share.

## Current implementation choices

The [database design](../database/design.md) explains these choices and their trade-offs. They can evolve as the product develops.

- Use INR and integer paise. Allocate leftover paise in stable instructor ID order. The seed uses simulated receipts and example media keys.
- Use a 1–5 rating and one review per enrollment. Store whole-number passing percentages from 1 to 100 and retain the threshold used on each attempt.
- Archive retired courses and retain existing enrollments. The current approach preserves free enrollments too. Permanent deletion of unused drafts is a proposed policy.
- Preserve the staff badge shown at posting time. Keep new-question alerts distinct from reply alerts.

## Decisions still open

- **Team and content changes.** How should co-instructors remove one another? How should adding a lesson affect a previously completed course?
- **Learning and feedback.** What counts as correct on a multiple-choice question? Are retries limited? Can staff review their own course if also enrolled?
- **Operations.** How should refunds and payments in flight during archival work? Which moderation actions and appeals should be available? How should learning suggestions be chosen?
- **Integrations.** Choose OAuth, payment and media providers during implementation. Deployment and optional AI assistance come later. A Python service remains an option.

Continue with [user flows](user-flows.md), then compare the [architecture](../architecture/hld.md), [ER diagrams](../database/er-diagram.md) and [database tests](../../tests/integration/database.sql).
