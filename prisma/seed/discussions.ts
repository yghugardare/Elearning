import type { Prisma } from "../../generated/prisma/client";
import type { Person } from "./catalog";

type Course = { id: string; lessons: string[] };

export async function addDiscussions(
  tx: Prisma.TransactionClient,
  users: Record<Person, string>,
  sql: Course,
  react: Course,
  python: Course,
  daysAgo: (days: number) => Date,
) {
  async function ask(
    course: Course,
    author: Person,
    text: string,
    days: number,
    lessonId?: string,
  ) {
    const createdAt = daysAgo(days);
    const question = await tx.question.create({
      data: { courseId: course.id, authorId: users[author], lessonId, text, createdAt },
    });
    // A direct mention and a course alert should produce one inbox item per staff member.
    const staff = await tx.teachingAssignment.findMany({ where: { courseId: course.id } });
    await tx.notification.createMany({
      data: staff.map(({ userId }) => ({
        recipientId: userId,
        questionId: question.id,
        createdAt,
        readAt: days > 1 ? daysAgo(days - 0.25) : null,
      })),
    });
    return question;
  }

  // Deliberately omit badges. The database snapshots the role for this course.
  async function reply(
    question: { id: string; authorId: string },
    author: Person,
    text: string,
    days: number,
    parentId?: string,
  ) {
    const createdAt = daysAgo(days);
    const answer = await tx.reply.create({
      data: { questionId: question.id, authorId: users[author], parentId, text, createdAt },
    });
    await tx.notification.create({
      data: {
        recipientId: question.authorId,
        questionId: question.id,
        replyId: answer.id,
        createdAt,
        readAt: days > 7 ? daysAgo(days - 0.5) : null,
      },
    });
    return answer;
  }

  const joins = await ask(
    sql,
    "mira",
    "@Rohan, why does my LEFT JOIN drop customers with no orders when I filter by date?",
    34,
    sql.lessons[2],
  );
  await tx.mention.create({ data: { questionId: joins.id, userId: users.rohan } });
  const hint = await reply(
    joins,
    "arjun",
    "I moved the date filter into the ON clause and got the missing rows back.",
    33.8,
  );
  const explanation = await reply(
    joins,
    "rohan",
    "Exactly. WHERE rejects the unmatched rows because their order date is NULL.",
    33.6,
    hint.id,
  );
  await reply(
    joins,
    "neel",
    "Try counting order IDs instead of COUNT(*) to get zero for those customers.",
    33.4,
    explanation.id,
  );

  const forms = await ask(react, "zoya", "Should I clear the form when the request times out?", 6);
  await reply(
    forms,
    "mira",
    "Keep the values so the learner can retry without retyping everything.",
    5,
  );
  const files = await ask(
    python,
    "tanvi",
    "How can I read a file with a byte order mark?",
    4,
    python.lessons[0],
  );
  await reply(
    files,
    "mira",
    "Try opening the file with encoding='utf-8-sig' before passing it to DictReader.",
    3,
  );

  // This unanswered question gives the teaching inbox a visible outstanding item.
  await ask(sql, "sid", "Is there a version of the dataset with a full year of orders?", 1);

  const report = await tx.report.create({
    data: {
      reporterId: users.mira,
      replyId: hint.id,
      createdAt: daysAgo(33),
      reason: "I thought this reply contained the graded quiz solution.",
    },
  });
  await tx.adminAction.create({
    data: {
      reportId: report.id,
      adminId: users.tara,
      action: "DISMISSED",
      reason: "The reply explains a practice query and contains no quiz answers.",
      createdAt: daysAgo(32),
    },
  });
}
