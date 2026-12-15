# User flows for the learning marketplace

Read the [product requirements](product-requirements.md) first. The IDs below refer to its acceptance criteria. These diagrams translate the tldraw sketch into intended user journeys. The examples use the fictional [seed data](../../prisma/seed.ts) so reviewers can explore the relationships before the screens exist.

## 1. Sign in and discover a course

**A1, A2.** A visitor wants to find a course and understand its price and content before enrolling.

```mermaid
flowchart TD
    Browse[Browse published courses] --> Filter[Search or filter by category]
    Filter --> Found{Matching courses?}
    Found -->|No| Adjust[Change keywords or clear filters]
    Adjust --> Filter
    Found -->|Yes| Details[Read outline, price, instructors and reviews]
    Details --> Action{Already signed in?}
    Action -->|Yes| Access[Check existing enrollment]
    Action -->|No| Login{Choose sign-in method}
    Login -->|Existing account| SignIn[Sign in]
    Login -->|New account| Register[Enter name, email and password]
    Register --> Verify[Verify email]
    Login -->|OAuth| Provider[Complete provider sign-in]
    SignIn --> Access
    Verify --> Access
    Provider --> Access
```

After sign-in, keep the selected course in context. Verification determines whether the account may teach. The choice of identity provider remains open.

## 2. Enroll, pay or resume

**E1, E2, C4.** Check existing access before public availability. That order lets a returning buyer continue an archived course.

```mermaid
flowchart TD
    Start[Open course from catalog or dashboard] --> Exists{Already enrolled?}
    Exists -->|Yes| Learn[Open course player]
    Exists -->|No| Published{Published?}
    Published -->|No| Closed[Unavailable for new enrollment]
    Published -->|Yes| Price{Free?}
    Price -->|Yes| Free[Create enrollment without payment]
    Free --> Learn
    Price -->|No| Checkout[Choose payment method]
    Checkout --> Result{Payment verified by server?}
    Result -->|Pending| Wait[Show pending status and wait for confirmation]
    Wait --> Result
    Result -->|Failed| Retry[Offer another attempt without granting access]
    Retry --> Checkout
    Result -->|Confirmed| Grant[Grant access once and allocate instructor shares]
    Grant --> Learn
```

- **Free.** Tanvi joins *React Forms That Work* without a payment record.
- **Paid.** Mira buys *SQL for Product Analytics*. One payment funds one enrollment and three instructor earnings. Replaying the confirmation must leave those totals unchanged.
- **Retry.** Siddharth's first SQL payment fails. A later successful attempt grants access. His earlier failed receipt stays in the history.
- **Retired.** Mira still sees her purchased design workshop after it leaves the catalog. Resolving a payment that settles during archival remains an open policy decision.

## 3. Finish a lesson and review the course

**C2, C3, L1–L3.** An enrolled learner opens a section. Each lesson includes one main activity and any attached resources.

```mermaid
flowchart TD
    Open[Choose a lesson] --> Kind{Lesson type}
    Kind -->|Video or reading| Content[Watch or read and open resources]
    Content --> Manual[Mark complete manually]
    Kind -->|Quiz| Submit[Submit selected answers]
    Submit --> Grade[Grade on the server and store the attempt]
    Grade --> Pass{Meets the threshold?}
    Pass -->|No| Failed[Show result without awarding completion]
    Failed -->|If another attempt is allowed| Submit
    Pass -->|Yes| Passed[Use passing attempt as proof]
    Passed --> Done[Record completion once]
    Manual --> Done
    Done --> Progress[Refresh section and course progress]
    Progress --> Next[Continue studying or leave feedback]
```

Mira scores 2/4 on the SQL quiz and then 3/4. Both attempts remain visible. Only the second meets the 75% threshold. Arjun finishes the four non-quiz lessons and scores 2/4, leaving him at 4/5 lessons. Zoya has an enrollment and zero completions. Her dashboard must still list the course.

**Feedback is independent of this sequence.** An enrolled learner can open the course review form, choose a rating, add feedback and later edit that review. The current model does not require 100% completion.

## 4. Ask a question and follow a thread

**Q1–Q3.** A learner can ask at course level or select the current lesson. This example follows the SQL joins lesson.

```mermaid
sequenceDiagram
    participant M as Mira (learner)
    participant LMS as Course discussion
    participant P as Arjun (peer)
    participant T as Rohan (TA)
    participant I as Neel (instructor)
    M->>LMS: Ask why a date filter drops customers and mention Rohan
    LMS->>LMS: Check access, lesson and staff mention
    LMS-->>T: One new question alert
    LMS-->>I: New question alert
    P->>LMS: Suggest moving the filter into the join
    LMS-->>M: Show peer response without staff badge
    T->>LMS: Reply to Arjun with an explanation
    LMS-->>M: Notify Mira of a TA reply
    I->>LMS: Add a follow-up about counting orders
    LMS-->>M: Notify Mira of an instructor reply
    M->>LMS: Open the thread from the dashboard
```

The sequence shows one TA and one instructor from a larger team. A direct mention should not duplicate the course alert. Reject a parent reply from another question or a lesson from a different course. The author cannot choose a badge. See [the seeded conversation](../../prisma/seed/discussions.ts).

## 5. Create, manage and retire a course

**A1, C1–C4, E2.** A verified user can begin teaching while keeping their learner dashboard.

```mermaid
flowchart TD
    Start[Choose to teach] --> Verified{Account verified?}
    Verified -->|No| Verify[Complete verification]
    Verify --> Verified
    Verified -->|Yes| Draft[Create draft and first instructor assignment]
    Draft --> Build[Choose category and price, arrange sections and lessons]
    Build --> Team[Optionally add co-instructors and assign TAs]
    Team --> Ready{Content and quiz settings valid?}
    Ready -->|No| Build
    Ready -->|Yes| Publish[Publish to the catalog]
    Publish --> Manage[Manage roster, questions, feedback and earnings]
    Manage -->|Edit| Edit[Update curriculum or team]
    Edit --> Manage
    Manage -->|Retire| Archive[Archive and stop new enrollments]
    Archive --> Preserve[Keep existing learner access]
```

Instructors share control regardless of who created the course. A later team change affects future allocations. Prior sales retain their original shares. The [low-level design](../architecture/lld.md) explores the proposed safeguard against two instructors leaving at the same time.

## 6. Work as a teaching assistant

**C1, Q2, Q3.** The teaching dashboard limits each TA to assigned courses. A proposed inbox prioritizes unanswered questions and direct mentions.

```mermaid
flowchart TD
    Start[Open teaching inbox or alert] --> Check{Current assignment on this course?}
    Check -->|No| Deny[Deny staff access to this course]
    Check -->|Yes| Read[Read the thread and relevant lesson]
    Read --> Reply[Submit a reply]
    Reply --> Allowed{Still assigned as TA?}
    Allowed -->|Yes| Badge[Publish with TA badge and notify learner]
    Allowed -->|No| Refresh[Refresh permissions before posting]
```

Mira helps Tanvi read a CSV file in Python but cannot edit that course's price or view earnings as a TA. If the assignment ends while a page is open, a stale form cannot grant staff privileges. The earlier reply keeps its historical badge.

## 7. Investigate a report as a platform administrator

**Proposed workflow.** The separate platform administrator role is confirmed. The following moderation actions are a first design for review.

```mermaid
flowchart TD
    Flag[User flags a course, reply or review] --> Queue[Open platform report queue]
    Queue --> Authorized{Platform administrator?}
    Authorized -->|No| Deny[Deny access]
    Authorized -->|Yes| Review[Read the report and inspect its target]
    Review --> Decision{Does the report need action?}
    Decision -->|No| Dismiss[Dismiss with a reason]
    Decision -->|Yes| Act[Choose a permitted moderation action]
    Dismiss --> Record[Record administrator, decision, reason and time]
    Act --> Record
```

In the example data, Mira flags Arjun's reply because she thinks it discloses a quiz solution. Tara reviews the thread and dismisses the report because it discusses a practice query. The decision and the original report remain separate records. See [the moderation model](../../prisma/moderation.prisma).

Another proposed support case begins when a learner says they paid but cannot open a course. Compare the receipt and enrollment for that learner and course, then record the finding. Refund authority and manual access changes still need a policy.

## Walk through the database

Open [explore.sql](../database/explore.sql) in pgAdmin on `elearning` and run one selection at a time. First predict the result from the flow, then inspect the corresponding [ER diagram](../database/er-diagram.md).

| Query | Question to answer |
| --- | --- |
| 1 · Roles | Why can Mira edit React and assist with Python while studying SQL? |
| 2 · Progress | Why is a student with zero completed lessons still listed? |
| 3 · Retakes | Which attempt proves quiz completion? |
| 4 · Replies | Which author has no staff badge, and which reply is the parent? |
| 5 · Earnings | How do three instructor shares add up to the original payment? |
