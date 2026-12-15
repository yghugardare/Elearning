-- Prisma describes the tables. PostgreSQL enforces these additional invariants
-- for every writer, including scripts that bypass the eventual HTTP API.
BEGIN;

ALTER TABLE "Course" ADD CHECK ("pricePaise" >= 0);
ALTER TABLE "Section" ADD CHECK (position > 0);
ALTER TABLE "QuizQuestion" ADD CHECK (position > 0);
ALTER TABLE "QuizOption" ADD CHECK (position > 0);
ALTER TABLE "Review" ADD CHECK (rating BETWEEN 1 AND 5);
ALTER TABLE "Resource" ADD CHECK (num_nonnulls(url, "assetKey") = 1);
ALTER TABLE "Report" ADD CHECK (num_nonnulls("courseId", "replyId", "reviewEnrollmentId") = 1);
ALTER TABLE "Payment" ADD CHECK ("amountPaise" > 0),
    ADD CHECK ((status = 'SUCCEEDED') = ("paidAt" IS NOT NULL));
ALTER TABLE "Earning" ADD CHECK ("amountPaise" >= 0);

-- IS NOT NULL is deliberate. A SQL CHECK accepts UNKNOWN as well as TRUE.
ALTER TABLE "Lesson" ADD CHECK (position > 0),
    ADD CONSTRAINT lesson_content CHECK (
        (kind = 'VIDEO' AND num_nonnulls("assetKey", "videoUrl") = 1 AND "passingPercent" IS NULL)
        OR (kind = 'READING' AND "assetKey" IS NOT NULL AND "videoUrl" IS NULL AND "passingPercent" IS NULL)
        OR (kind = 'QUIZ' AND "assetKey" IS NULL AND "videoUrl" IS NULL
            AND "passingPercent" IS NOT NULL AND "passingPercent" BETWEEN 1 AND 100)
    );
ALTER TABLE "QuizAttempt" ADD CHECK (total > 0 AND correct BETWEEN 0 AND total),
    ADD CHECK ("passingPercent" BETWEEN 1 AND 100);

-- A new teaching assignment must belong to a verified instructor.
CREATE FUNCTION check_instructor() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM "User" WHERE id = NEW."userId" AND "emailVerifiedAt" IS NOT NULL) THEN
        RAISE EXCEPTION 'An instructor needs a verified email' USING ERRCODE = '23514';
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER verified_instructor BEFORE INSERT OR UPDATE ON "TeachingAssignment"
    FOR EACH ROW WHEN (NEW.role = 'INSTRUCTOR') EXECUTE FUNCTION check_instructor();

-- Changing a video into a quiz could turn manual progress into a passing grade.
-- Create a new lesson for a different type. Editing its content remains possible.
CREATE FUNCTION reject_record_change() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    RAISE EXCEPTION 'Cannot rewrite % history', TG_TABLE_NAME USING ERRCODE = '23514';
END $$;

CREATE TRIGGER fixed_lesson_kind BEFORE UPDATE ON "Lesson"
    FOR EACH ROW WHEN (OLD.kind <> NEW.kind) EXECUTE FUNCTION reject_record_change();

CREATE TRIGGER fixed_quiz_result BEFORE UPDATE ON "QuizAttempt"
    FOR EACH ROW EXECUTE FUNCTION reject_record_change();

-- A quiz uses its threshold at submission time. Reject a stale grading request
-- if the instructor has just changed the threshold.
CREATE FUNCTION check_quiz_lesson() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
    threshold smallint;
BEGIN
    SELECT "passingPercent" INTO threshold FROM "Lesson"
        WHERE id = NEW."lessonId" AND kind = 'QUIZ' FOR SHARE;
    IF threshold IS NULL THEN
        RAISE EXCEPTION 'Expected a quiz lesson' USING ERRCODE = '23514';
    END IF;
    IF TG_TABLE_NAME = 'QuizAttempt' THEN
        IF NEW."passingPercent" <> threshold THEN
            RAISE EXCEPTION 'Quiz threshold has changed' USING ERRCODE = '23514';
        END IF;
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER quiz_questions_only BEFORE INSERT OR UPDATE OF "lessonId" ON "QuizQuestion"
    FOR EACH ROW EXECUTE FUNCTION check_quiz_lesson();
CREATE TRIGGER quiz_results_only BEFORE INSERT ON "QuizAttempt"
    FOR EACH ROW EXECUTE FUNCTION check_quiz_lesson();

CREATE FUNCTION check_completion() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF EXISTS (SELECT 1 FROM "Lesson" WHERE id = NEW."lessonId" AND kind = 'QUIZ') THEN
        -- Integer cross-multiplication preserves the exact boundary, including 2/3 < 67%.
        IF NOT EXISTS (
            SELECT 1 FROM "QuizAttempt"
            WHERE id = NEW."attemptId" AND "lessonId" = NEW."lessonId"
                AND "enrollmentId" = NEW."enrollmentId"
                AND correct::bigint * 100 >= total::bigint * "passingPercent"
        ) THEN
            RAISE EXCEPTION 'A passing attempt is required for this quiz' USING ERRCODE = '23514';
        END IF;
    ELSIF NEW."attemptId" IS NOT NULL THEN
        RAISE EXCEPTION 'Video and reading completion is manual' USING ERRCODE = '23514';
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER valid_completion BEFORE INSERT OR UPDATE ON "LessonProgress"
    FOR EACH ROW EXECUTE FUNCTION check_completion();

-- Keep replies in the same thread. Text edits must preserve the original attribution.
ALTER TABLE "Reply" ADD CHECK ("parentId" IS DISTINCT FROM id);
CREATE TRIGGER fixed_attribution BEFORE UPDATE ON "Reply"
    FOR EACH ROW WHEN (
        (OLD."questionId", OLD."authorId", OLD."parentId", OLD.badge)
        IS DISTINCT FROM (NEW."questionId", NEW."authorId", NEW."parentId", NEW.badge)
    ) EXECUTE FUNCTION reject_record_change();

CREATE FUNCTION snapshot_badge() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    -- A peer may reply even if no assignment matches. SELECT INTO assigns NULL then.
    SELECT staff.role INTO NEW.badge
    FROM "Question" q JOIN "TeachingAssignment" staff ON staff."courseId" = q."courseId"
    WHERE q.id = NEW."questionId" AND staff."userId" = NEW."authorId";
    RETURN NEW;
END $$;

CREATE TRIGGER assign_reply_badge BEFORE INSERT ON "Reply"
    FOR EACH ROW EXECUTE FUNCTION snapshot_badge();

-- The normal compound unique index permits duplicate NULL reply IDs.
CREATE UNIQUE INDEX notification_question_once ON "Notification" ("recipientId", "questionId")
    WHERE "replyId" IS NULL;

-- A sale and its shares commit with enrollment. Existing enrollments are left
-- untouched when the catalog price or publication status changes.
CREATE FUNCTION grant_access() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
    price integer;
    paid integer;
BEGIN
    SELECT "pricePaise" INTO price FROM "Course"
        WHERE id = NEW."courseId" AND status = 'PUBLISHED' FOR SHARE;
    IF price IS NULL THEN
        RAISE EXCEPTION 'Course is closed for enrollment' USING ERRCODE = '23514';
    END IF;
    IF NEW."paymentId" IS NULL THEN
        IF price > 0 THEN
            RAISE EXCEPTION 'Paid course requires payment' USING ERRCODE = '23514';
        END IF;
        RETURN NEW;
    END IF;

    SELECT "amountPaise" INTO paid FROM "Payment"
        WHERE id = NEW."paymentId" AND status = 'SUCCEEDED' FOR SHARE;
    IF paid IS NULL THEN
        RAISE EXCEPTION 'Payment has not succeeded' USING ERRCODE = '23514';
    END IF;

    -- The payment is a price snapshot. Assign the indivisible remainder in a
    -- stable order so the sum equals the receipt even for a three-way split.
    INSERT INTO "Earning" ("paymentId", "instructorId", "amountPaise")
    SELECT NEW."paymentId", "userId",
        paid / n + CASE WHEN rank_no <= paid % n THEN 1 ELSE 0 END
    FROM (
        SELECT "userId", count(*) OVER () AS n, row_number() OVER (ORDER BY "userId") AS rank_no
        FROM "TeachingAssignment"
        WHERE "courseId" = NEW."courseId" AND role = 'INSTRUCTOR'
    ) team;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'A paid sale requires an instructor' USING ERRCODE = '23514';
    END IF;
    RETURN NEW;
END $$;

-- AFTER INSERT avoids creating shares for a duplicate enrollment skipped by ON CONFLICT.
CREATE TRIGGER enrollment_grant AFTER INSERT ON "Enrollment"
    FOR EACH ROW EXECUTE FUNCTION grant_access();

CREATE TRIGGER fixed_enrollment BEFORE UPDATE ON "Enrollment"
    FOR EACH ROW WHEN (
        (OLD."courseId", OLD."userId", OLD."paymentId")
        IS DISTINCT FROM (NEW."courseId", NEW."userId", NEW."paymentId")
    ) EXECUTE FUNCTION reject_record_change();

COMMIT;
