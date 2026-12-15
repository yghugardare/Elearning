-- Run after migrations with pnpm db:test. Every fixture is rolled back.
-- A negative test catches only the expected SQLSTATE. Unexpected errors fail the test.
BEGIN;
DO $$
DECLARE
    learner uuid := gen_random_uuid();
    peer uuid := gen_random_uuid();
    teacher uuid := gen_random_uuid();
    assistant uuid := gen_random_uuid();
    free_course uuid := gen_random_uuid();
    paid_course uuid := gen_random_uuid();
    section_id uuid := gen_random_uuid();
    video uuid := gen_random_uuid();
    reading uuid := gen_random_uuid();
    quiz uuid := gen_random_uuid();
    access_id uuid := gen_random_uuid();
    peer_access uuid := gen_random_uuid();
    attempt uuid;
    payment_id uuid := gen_random_uuid();
    thread uuid := gen_random_uuid();
    other_thread uuid := gen_random_uuid();
    peer_reply uuid := gen_random_uuid();
    actual_badge "TeachingRole";
BEGIN
    INSERT INTO "User" (id, email, "fullName", "emailVerifiedAt")
    SELECT id, id::text || '@example.test', 'Test', now()
    FROM unnest(ARRAY[learner,peer,teacher,assistant]) AS ids(id);

    INSERT INTO "Course" (id, "creatorId", title, slug, status, "pricePaise") VALUES
        (free_course, teacher, 'Free', free_course::text, 'PUBLISHED', 0),
        (paid_course, teacher, 'Paid', paid_course::text, 'PUBLISHED', 10000);
    INSERT INTO "TeachingAssignment" ("courseId", "userId", role) VALUES
        (free_course, teacher, 'INSTRUCTOR'), (free_course, assistant, 'TA'),
        (paid_course, teacher, 'INSTRUCTOR'), (paid_course, peer, 'INSTRUCTOR'),
        (paid_course, assistant, 'TA');

    -- A third instructor makes the split uneven by one paisa.
    WITH extra AS (
        INSERT INTO "User" (email, "fullName", "emailVerifiedAt")
        VALUES (gen_random_uuid()::text || '@example.test', 'Third', now()) RETURNING id
    )
    INSERT INTO "TeachingAssignment" ("courseId", "userId", role)
    SELECT paid_course, id, 'INSTRUCTOR' FROM extra;

    BEGIN
        UPDATE "User" SET "emailVerifiedAt" = NULL WHERE id = learner;
        INSERT INTO "TeachingAssignment" ("courseId", "userId", role) VALUES (free_course, learner, 'INSTRUCTOR');
        RAISE EXCEPTION 'An unverified account became an instructor';
    EXCEPTION WHEN check_violation THEN NULL;
    END;

    INSERT INTO "Enrollment" (id, "userId", "courseId") VALUES
        (access_id, learner, free_course), (peer_access, peer, free_course);
    INSERT INTO "Section" (id, "courseId", title, position) VALUES (section_id, free_course, 'Intro', 1);
    INSERT INTO "Lesson" (id, "sectionId", "courseId", title, position, kind, "assetKey", "passingPercent") VALUES
        (video, section_id, free_course, 'Watch', 1, 'VIDEO', 'video.mp4', NULL),
        (reading, section_id, free_course, 'Read', 2, 'READING', 'notes.pdf', NULL),
        (quiz, section_id, free_course, 'Test', 3, 'QUIZ', NULL, 67);

    INSERT INTO "LessonProgress" ("enrollmentId", "lessonId", "courseId") VALUES
        (access_id, video, free_course), (access_id, reading, free_course);
    BEGIN
        INSERT INTO "LessonProgress" ("enrollmentId", "lessonId", "courseId") VALUES (access_id, quiz, free_course);
        RAISE EXCEPTION 'Manual quiz completion succeeded';
    EXCEPTION WHEN check_violation THEN NULL;
    END;

    INSERT INTO "QuizAttempt" ("enrollmentId", "lessonId", "courseId", correct, total, "passingPercent")
        VALUES (access_id, quiz, free_course, 2, 3, 67) RETURNING id INTO attempt;
    BEGIN
        INSERT INTO "LessonProgress" ("enrollmentId", "lessonId", "courseId", "attemptId")
            VALUES (access_id, quiz, free_course, attempt);
        RAISE EXCEPTION 'Rounded 66.67 percent up to a pass';
    EXCEPTION WHEN check_violation THEN NULL;
    END;

    UPDATE "Lesson" SET "passingPercent" = 75 WHERE id = quiz;
    INSERT INTO "QuizAttempt" ("enrollmentId", "lessonId", "courseId", correct, total, "passingPercent")
        VALUES (access_id, quiz, free_course, 3, 4, 75) RETURNING id INTO attempt;
    INSERT INTO "LessonProgress" ("enrollmentId", "lessonId", "courseId", "attemptId")
        VALUES (access_id, quiz, free_course, attempt);
    BEGIN
        INSERT INTO "LessonProgress" ("enrollmentId", "lessonId", "courseId", "attemptId")
            VALUES (peer_access, quiz, free_course, attempt);
        RAISE EXCEPTION 'A peer borrowed another learner''s attempt';
    EXCEPTION WHEN check_violation OR foreign_key_violation THEN NULL;
    END;

    -- The peer teaches the paid course but has no badge here.
    INSERT INTO "Question" (id, "authorId", "courseId", text) VALUES
        (thread, learner, free_course, 'Help'), (other_thread, learner, free_course, 'Another topic');
    INSERT INTO "Reply" (id, "authorId", "questionId", text, badge)
        VALUES (peer_reply, peer, thread, 'Peer', 'INSTRUCTOR') RETURNING badge INTO actual_badge;
    IF actual_badge IS NOT NULL THEN RAISE EXCEPTION 'Peer gained a staff badge'; END IF;
    INSERT INTO "Reply" ("authorId", "questionId", "parentId", text)
        VALUES (assistant, thread, peer_reply, 'Follow-up') RETURNING badge INTO actual_badge;
    IF actual_badge IS DISTINCT FROM 'TA' THEN RAISE EXCEPTION 'TA badge missing'; END IF;
    BEGIN
        INSERT INTO "Reply" ("authorId", "questionId", "parentId", text)
            VALUES (teacher, other_thread, peer_reply, 'Wrong thread');
        RAISE EXCEPTION 'Reply crossed questions';
    EXCEPTION WHEN foreign_key_violation THEN NULL;
    END;

    BEGIN
        INSERT INTO "Enrollment" ("userId", "courseId") VALUES (learner, paid_course);
        RAISE EXCEPTION 'Paid access granted without a payment';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    INSERT INTO "Payment" (id, "userId", "courseId", "amountPaise", provider, "providerRef")
        VALUES (payment_id, learner, paid_course, 10000, 'test', payment_id::text);
    BEGIN
        INSERT INTO "Enrollment" ("userId", "courseId", "paymentId") VALUES (learner, paid_course, payment_id);
        RAISE EXCEPTION 'Pending payment granted access';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    UPDATE "Payment" SET status = 'SUCCEEDED', "paidAt" = now() WHERE id = payment_id;
    INSERT INTO "Enrollment" ("userId", "courseId", "paymentId") VALUES (learner, paid_course, payment_id);
    IF (SELECT array_agg("amountPaise" ORDER BY "amountPaise") FROM "Earning" WHERE "paymentId" = payment_id)
        IS DISTINCT FROM ARRAY[3333,3333,3334]
        OR EXISTS (SELECT 1 FROM "Earning" WHERE "paymentId" = payment_id AND "instructorId" = assistant)
    THEN RAISE EXCEPTION 'Incorrect revenue split'; END IF;
    UPDATE "Course" SET status = 'ARCHIVED' WHERE id = paid_course;
    IF NOT EXISTS (SELECT 1 FROM "Enrollment" WHERE "paymentId" = payment_id) THEN
        RAISE EXCEPTION 'Archival removed paid access';
    END IF;
    BEGIN
        UPDATE "Course" SET "pricePaise" = 0 WHERE id = paid_course;
        INSERT INTO "Enrollment" ("userId", "courseId") VALUES (assistant, paid_course);
        RAISE EXCEPTION 'Archived course admitted a new learner';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
END $$;
ROLLBACK;
