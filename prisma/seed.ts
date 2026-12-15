import "dotenv/config";
import { PrismaPg } from "@prisma/adapter-pg";
import { PrismaClient, type Prisma } from "../generated/prisma/client";
import { addSqlQuiz, catalog, createCourse, people, type Person } from "./seed/catalog";
import { addDiscussions } from "./seed/discussions";

// This ID is the marker for the entire committed scenario. Because all inserts
// share one transaction, another run can safely leave local edits untouched.
const demoAdminId = "3e75fdad-11a9-4bba-9365-bbfea9a7cb8e";
const day = 86_400_000;
const now = Date.now();
const daysAgo = (days: number) => new Date(now - days * day);

async function seed(tx: Prisma.TransactionClient) {
  if (await tx.user.findUnique({ where: { id: demoAdminId } })) {
    console.log("LMS example already present. No rows changed.");
    return;
  }

  const users = {} as Record<Person, string>;
  for (const name of Object.keys(people) as Person[]) {
    const { id } = await tx.user.create({
      data: {
        id: name === "tara" ? demoAdminId : undefined,
        fullName: people[name],
        email: `${name}@lms.example.test`,
        platformRole: name === "tara" ? "ADMIN" : "MEMBER",
        createdAt: daysAgo(200),
        emailVerifiedAt: name === "om" ? null : daysAgo(199),
      },
    });
    users[name] = id;
  }

  const sql = await createCourse(tx, catalog.sql, users, daysAgo(90));
  const react = await createCourse(tx, catalog.react, users, daysAgo(85));
  const python = await createCourse(tx, catalog.python, users, daysAgo(80));
  const design = await createCourse(tx, catalog.design, users, daysAgo(180));
  const quiz = await addSqlQuiz(tx, sql.id);
  await tx.resource.create({
    data: {
      lessonId: sql.lessons[2],
      title: "PostgreSQL tutorial on joins",
      url: "https://www.postgresql.org/docs/18/tutorial-join.html",
    },
  });

  // Use synthetic receipts only. The enrollment trigger distributes integer
  // paise to the actual instructors, so these examples also exercise the split.
  async function checkout(
    course: typeof sql,
    person: Person,
    days: number,
    status: "SUCCEEDED" | "PENDING" | "FAILED",
  ) {
    const ref = `demo-${course.slug}-${person}-${days}`;
    const payment = await tx.payment.create({
      data: {
        provider: "demo",
        providerRef: ref,
        userId: users[person],
        courseId: course.id,
        status,
        amountPaise: course.pricePaise,
        createdAt: daysAgo(days + 0.001),
        paidAt: status === "SUCCEEDED" ? daysAgo(days) : null,
      },
    });
    if (status !== "PENDING") {
      await tx.paymentEvent.create({
        data: {
          provider: "demo",
          paymentId: payment.id,
          eventId: `${ref}-${status}`,
          receivedAt: daysAgo(days),
        },
      });
    }
    return payment.id;
  }

  async function enroll(course: typeof sql, person: Person, days: number, completed: number) {
    const paymentId = course.pricePaise ? await checkout(course, person, days, "SUCCEEDED") : null;
    const enrollment = await tx.enrollment.create({
      data: { userId: users[person], courseId: course.id, enrolledAt: daysAgo(days), paymentId },
    });
    if (completed > 0) {
      await tx.lessonProgress.createMany({
        data: course.lessons.slice(0, completed).map((lessonId, index) => ({
          lessonId,
          enrollmentId: enrollment.id,
          courseId: course.id,
          completedAt: daysAgo(days - index - 1),
        })),
      });
    }
    return enrollment.id;
  }

  const mira = await enroll(sql, "mira", 42, 4);
  const arjun = await enroll(sql, "arjun", 36, 4);
  await enroll(sql, "tanvi", 22, 2);
  await enroll(sql, "sid", 8, 1);
  await enroll(sql, "zoya", 2, 0);
  await checkout(sql, "sid", 9, "FAILED");
  await checkout(python, "neel", 1, "PENDING");

  const tanvi = await enroll(react, "tanvi", 51, 4);
  await enroll(react, "neel", 35, 2);
  await enroll(react, "zoya", 9, 1);
  await enroll(react, "sid", 6, 0);
  const zoya = await enroll(python, "zoya", 33, 4);
  await enroll(python, "arjun", 27, 3);
  await enroll(python, "tanvi", 18, 1);

  // Archive only after the historical purchases. Past access survives closure.
  await enroll(design, "mira", 150, 2);
  await enroll(design, "neel", 120, 1);
  await tx.course.update({ where: { id: design.id }, data: { status: "ARCHIVED" } });

  // A failed attempt is valuable history. Only a passing attempt backs progress.
  for (const [enrollmentId, correct, days] of [
    [mira, 2, 30],
    [mira, 3, 28],
    [arjun, 2, 21],
  ] as const) {
    const submittedAt = daysAgo(days);
    const attempt = await tx.quizAttempt.create({
      data: {
        enrollmentId,
        lessonId: quiz.id,
        courseId: sql.id,
        submittedAt,
        correct,
        total: quiz.total,
        passingPercent: quiz.passingPercent,
      },
    });
    if (correct * 100 >= quiz.total * quiz.passingPercent) {
      await tx.lessonProgress.create({
        data: {
          enrollmentId,
          courseId: sql.id,
          lessonId: quiz.id,
          attemptId: attempt.id,
          completedAt: submittedAt,
        },
      });
    }
  }

  await tx.review.createMany({
    data: [
      {
        enrollmentId: mira,
        rating: 5,
        feedback: "The missing customers exercise finally made LEFT JOIN click.",
        createdAt: daysAgo(26),
      },
      {
        enrollmentId: arjun,
        rating: 4,
        feedback: "More examples of COUNT with nulls would help me on the quiz.",
        createdAt: daysAgo(20),
      },
      {
        enrollmentId: tanvi,
        rating: 5,
        feedback: "I fixed the keyboard flow in our event form using the checklist.",
        createdAt: daysAgo(40),
      },
      {
        enrollmentId: zoya,
        rating: 4,
        feedback: "The CSV cleanup script saved me a morning of work.",
        createdAt: daysAgo(12),
      },
    ],
  });
  await addDiscussions(tx, users, sql, react, python, daysAgo);
}

async function main() {
  const connectionString = process.env.DATABASE_URL;
  if (!connectionString) throw new Error("Set DATABASE_URL in .env first.");
  const target = new URL(connectionString);
  if (
    !["localhost", "127.0.0.1", "[::1]"].includes(target.hostname) ||
    target.pathname !== "/elearning"
  ) {
    throw new Error("This example seed is intended for the local elearning database.");
  }
  const db = new PrismaClient({ adapter: new PrismaPg({ connectionString }) });
  try {
    await db.$transaction(seed, { timeout: 30_000 });
    console.log("LMS seed complete.");
  } finally {
    await db.$disconnect();
  }
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
