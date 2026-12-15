# LMS entity relationship diagrams

Read each view as a slice of **one PostgreSQL database**. A repeated name such as `Course` refers to the same table in every diagram. The boxes highlight the keys and fields that explain the design. The diagrams omit routine columns and some supporting foreign keys for readability.

**Notation** — `||` means exactly one, `o|` zero or one, `o{` zero or many, and `|{` one or many. PK is a primary key, FK a foreign key and UK a unique key. Two PK fields in one box form a single composite key.

## 1. Who can teach and who can learn?

Follow the two paths from User to Course. Buying SQL gives Mira an enrollment. Becoming a TA in React gives her a teaching assignment. Neither relationship grants permission in the other course.

```mermaid
erDiagram
    User ||--o{ TeachingAssignment : holds
    Course ||--o{ TeachingAssignment : staffs
    User ||--o{ Enrollment : joins
    Course ||--o{ Enrollment : admits
    Category o|--o{ Course : groups
    User ||--o{ Course : creates
    User {
        uuid id PK
        string email UK
        datetime emailVerifiedAt
        PlatformRole platformRole
    }
    TeachingAssignment {
        uuid courseId PK, FK
        uuid userId PK, FK
        TeachingRole role
    }
    Course {
        uuid id PK
        uuid creatorId FK
        uuid categoryId FK
        string slug UK
        CourseStatus status
        int pricePaise
    }
    Enrollment {
        uuid id PK
        uuid userId FK
        uuid courseId FK
        uuid paymentId FK
    }
```

The creator is historical attribution. Every assigned instructor has equal authority. A platform administrator is a separate account-level permission. A course can have many learners, but each learner has at most one enrollment per course.

## 2. What does a course contain?

A lesson has one primary type. Attachments are independent, so a video lesson can also include a PDF, a link and a ZIP file. A quiz has its own questions, distinct from student discussion threads.

```mermaid
erDiagram
    Course ||--o{ Section : contains
    Section ||--o{ Lesson : orders
    Lesson ||--o{ Resource : attaches
    Lesson ||--o{ QuizQuestion : asks
    QuizQuestion ||--o{ QuizOption : offers
    Section {
        uuid id PK
        uuid courseId FK
        int position
    }
    Lesson {
        uuid id PK
        uuid courseId FK
        uuid sectionId FK
        int position
        LessonKind kind
        string videoUrl
        string assetKey
        int passingPercent
    }
    QuizQuestion {
        uuid id PK
        uuid lessonId FK
        ChoiceMode mode
        string prompt
    }
    QuizOption {
        uuid id PK
        uuid questionId FK
        boolean isCorrect
    }
```

## 3. When is a lesson complete?

The absence of a progress row means “to do”. A video or reading can be marked manually. A quiz completion must point to a passing attempt by that same enrollment on that same lesson. Retakes remain visible even after completion.

```mermaid
erDiagram
    Enrollment ||--o{ LessonProgress : completes
    Lesson ||--o{ LessonProgress : measures
    Enrollment ||--o{ QuizAttempt : submits
    Lesson ||--o{ QuizAttempt : assesses
    QuizAttempt o|--o| LessonProgress : proves
    LessonProgress {
        uuid enrollmentId PK, FK
        uuid lessonId PK, FK
        uuid attemptId FK
        datetime completedAt
    }
    QuizAttempt {
        uuid id PK
        uuid enrollmentId FK
        uuid lessonId FK
        int correct
        int total
        int passingPercent
    }
```

A score of 3/4 qualifies at 75%. A score of 2/3 falls short at 67% even if a display rounds it up. Section completion follows the learner's completed lessons.

## 4. How does a sale become access?

A free enrollment skips payment. A successful purchase grants one enrollment and freezes each instructor's share at the time of sale. A failed attempt grants nothing. Archiving the course leaves purchased enrollments intact.

```mermaid
erDiagram
    User ||--o{ Payment : attempts
    Course ||--o{ Payment : prices
    Payment ||--o{ PaymentEvent : receives
    Payment o|--o| Enrollment : funds
    Payment ||--o{ Earning : allocates
    User ||--o{ Earning : earns
    Enrollment ||--o| Review : permits
    Payment {
        uuid id PK
        uuid userId FK
        uuid courseId FK
        int amountPaise
        PaymentStatus status
    }
    Earning {
        uuid paymentId PK, FK
        uuid instructorId PK, FK
        int amountPaise
    }
```

## 5. How does a learner get help?

Questions belong to a course and optionally a lesson. Students can reply to peers. A staff badge records the author's assignment in that course when the reply was posted. A parent reply belongs to the same question.

```mermaid
erDiagram
    Course ||--o{ Question : hosts
    Lesson o|--o{ Question : contextualizes
    User ||--o{ Question : asks
    Question ||--o{ Reply : receives
    Reply o|--o{ Reply : nests
    User ||--o{ Reply : writes
    Question ||--o{ Mention : tags
    User ||--o{ Mention : receives
    User ||--o{ Notification : reads
    Question ||--o{ Notification : concerns
    Reply o|--o{ Notification : prompts
    Reply {
        uuid id PK
        uuid questionId FK
        uuid parentId FK
        uuid authorId FK
        TeachingRole badge
    }
```

## 6. Who handles a reported item?

This proposed starting scope lets the platform admin investigate reports across courses. A report identifies exactly one target. An action records the administrator, reason and time of a decision.

```mermaid
erDiagram
    User ||--o{ Report : files
    Course o|--o{ Report : flagged
    Reply o|--o{ Report : flagged
    Review o|--o{ Report : flagged
    Report ||--o{ AdminAction : records
    User ||--o{ AdminAction : decides
```

See the [low-level design](../architecture/lld.md) for transaction examples. Edit the Mermaid blocks directly when relationships change so reviewers can see the differences alongside the migration.
