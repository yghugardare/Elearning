-- Open this file in pgAdmin's Query Tool on elearning.
-- Highlight one SELECT at a time and press F5. These queries only read data.

-- 1. One account, four courses. Mira retains access to the retired workshop.
SELECT u."fullName", c.title, c.status, 'LEARNER' AS role
FROM "User" u
JOIN "Enrollment" e ON e."userId" = u.id
JOIN "Course" c ON c.id = e."courseId"
WHERE u.email = 'mira@lms.example.test'
UNION ALL
SELECT u."fullName", c.title, c.status, t.role::text
FROM "User" u
JOIN "TeachingAssignment" t ON t."userId" = u.id
JOIN "Course" c ON c.id = t."courseId"
WHERE u.email = 'mira@lms.example.test'
ORDER BY title;

-- 2. A LEFT JOIN keeps students who have not completed a single lesson.
-- COUNT(p."lessonId") ignores missing completions. COUNT(*) would count them.
SELECT u."fullName", count(p."lessonId") AS completed, count(l.id) AS lessons,
       round(100.0 * count(p."lessonId") / count(l.id), 1) AS percent_complete
FROM "Course" c
JOIN "Enrollment" e ON e."courseId" = c.id
JOIN "User" u ON u.id = e."userId"
JOIN "Lesson" l ON l."courseId" = c.id
LEFT JOIN "LessonProgress" p ON p."enrollmentId" = e.id AND p."lessonId" = l.id
WHERE c.slug = 'sql-for-product-analytics'
GROUP BY u.id
ORDER BY completed DESC, u."fullName";

-- 3. Compare Mira's two attempts. The passing attempt proves the completion.
SELECT u."fullName", l.title, a."submittedAt", a.correct, a.total,
       round(100.0 * a.correct / a.total, 1) AS score_percent,
       a."passingPercent", p."completedAt"
FROM "QuizAttempt" a
JOIN "Enrollment" e ON e.id = a."enrollmentId"
JOIN "User" u ON u.id = e."userId"
JOIN "Lesson" l ON l.id = a."lessonId"
LEFT JOIN "LessonProgress" p ON p."attemptId" = a.id
WHERE u.email = 'mira@lms.example.test'
ORDER BY a."submittedAt";

-- 4. Follow the reply chain. A peer has a NULL badge even if they teach elsewhere.
SELECT q.text AS question, u."fullName", coalesce(r.badge::text, 'PEER') AS author_role,
       parent.text AS responding_to, r.text AS reply
FROM "Question" q
JOIN "Course" c ON c.id = q."courseId"
JOIN "Reply" r ON r."questionId" = q.id
JOIN "User" u ON u.id = r."authorId"
LEFT JOIN "Reply" parent ON parent.id = r."parentId"
WHERE c.slug = 'sql-for-product-analytics'
ORDER BY q."createdAt", r."createdAt";

-- 5. A single INR 1,499 payment produces three earnings rows. The window
-- sum keeps each instructor visible while checking that no paisa was lost.
SELECT c.title, u."fullName" AS instructor,
       round(e."amountPaise" / 100.0, 2) AS share_inr,
       sum(e."amountPaise") OVER (PARTITION BY p.id) = p."amountPaise" AS balanced
FROM "Payment" p
JOIN "Course" c ON c.id = p."courseId"
JOIN "Earning" e ON e."paymentId" = p.id
JOIN "User" u ON u.id = e."instructorId"
WHERE p.provider = 'demo' AND p."providerRef" = 'demo-sql-for-product-analytics-mira-42'
ORDER BY instructor;
