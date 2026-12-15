import type { Prisma } from "../../generated/prisma/client";

export const people = {
  mira: "Mira Iyer",
  neel: "Neel Kulkarni",
  aisha: "Aisha Khan",
  kavya: "Kavya Menon",
  rohan: "Rohan Shah",
  arjun: "Arjun Rao",
  diya: "Diya Nair",
  tanvi: "Tanvi Joshi",
  sid: "Siddharth Sen",
  zoya: "Zoya Mirza",
  om: "Om Desai",
  tara: "Tara Bhat",
};

export type Person = keyof typeof people;

type CoursePlan = {
  title: string;
  slug: string;
  category: string;
  description: string;
  pricePaise: number;
  instructors: [Person, ...Person[]];
  assistants: Person[];
  // Each pair gives the section's video and reading. File keys are examples only.
  sections: [title: string, video: string, reading: string][];
};

export const catalog = {
  sql: {
    title: "SQL for Product Analytics",
    slug: "sql-for-product-analytics",
    category: "Data Analytics",
    description: "Turn raw orders and customer records into a weekly retention report.",
    pricePaise: 149900,
    instructors: ["neel", "aisha", "kavya"],
    assistants: ["rohan", "diya"],
    sections: [
      ["Explore an orders table", "Filter orders by date", "Null values and missing totals"],
      ["Combine tables", "Keep customers with no orders", "A checklist for debugging joins"],
    ],
  },
  react: {
    title: "React Forms That Work",
    slug: "react-forms-that-work",
    category: "Web Development",
    description: "Build a workshop registration form with clear validation and error recovery.",
    pricePaise: 0,
    instructors: ["mira"],
    assistants: ["arjun"],
    sections: [
      ["Form state", "Capture an attendee name", "Controlled and uncontrolled inputs"],
      ["Accessible feedback", "Focus the first invalid field", "Test the form with a keyboard"],
    ],
  },
  python: {
    title: "Automate CSV Reports with Python",
    slug: "automate-csv-reports",
    category: "Data Analytics",
    description: "Clean monthly sales exports and produce repeatable summaries.",
    pricePaise: 89900,
    instructors: ["rohan", "diya"],
    assistants: ["mira"],
    sections: [
      ["Import messy files", "Read a CSV with headers", "Handle inconsistent dates"],
      ["Publish a summary", "Group revenue by month", "Check the output against source totals"],
    ],
  },
  design: {
    title: "Interface Design Workshop · 2025 Edition",
    slug: "interface-design-2025",
    category: "Product Design",
    description: "A past workshop on turning a low-fidelity sketch into a reusable layout.",
    pricePaise: 49900,
    instructors: ["kavya"],
    assistants: [],
    sections: [["Layout fundamentals", "Sketch a course card", "Spacing and hierarchy worksheet"]],
  },
} satisfies Record<string, CoursePlan>;

// Answer indices are zero-based. More than one correct index makes the
// question multiple-choice. Display positions in PostgreSQL start at one.
const quiz: [string, string[], number[]][] = [
  ["Which clause filters rows before grouping?", ["WHERE", "HAVING", "ORDER BY"], [0]],
  ["Which join keeps every customer on the left?", ["INNER JOIN", "LEFT JOIN", "CROSS JOIN"], [1]],
  ["What does COUNT(*) count?", ["Only distinct IDs", "Non-null prices", "All rows"], [2]],
  ["Which functions aggregate rows?", ["SUM", "LOWER", "AVG", "TRIM"], [0, 2]],
];

export async function createCourse(
  tx: Prisma.TransactionClient,
  plan: CoursePlan,
  users: Record<Person, string>,
  createdAt: Date,
) {
  // Reuse a category if someone has already followed the pgAdmin exercise.
  const category = await tx.category.upsert({
    where: { name: plan.category },
    update: {},
    create: { name: plan.category },
  });
  const course = await tx.course.create({
    data: {
      title: plan.title,
      description: plan.description,
      slug: plan.slug,
      pricePaise: plan.pricePaise,
      creatorId: users[plan.instructors[0]],
      categoryId: category.id,
      status: "PUBLISHED",
      createdAt,
    },
  });
  const courseId = course.id;
  await tx.teachingAssignment.createMany({
    data: [
      ...plan.instructors.map((name) => ({ userId: users[name], role: "INSTRUCTOR" as const })),
      ...plan.assistants.map((name) => ({ userId: users[name], role: "TA" as const })),
    ].map((member) => ({ ...member, courseId, assignedAt: createdAt })),
  });

  const lessons: string[] = [];
  for (const [index, [title, video, reading]] of plan.sections.entries()) {
    const section = await tx.section.create({ data: { courseId, title, position: index + 1 } });
    const base = { courseId, sectionId: section.id };
    const key = `demo/${course.slug}/section-${section.position}`;
    const watch = await tx.lesson.create({
      data: { ...base, position: 1, title: video, kind: "VIDEO", assetKey: `${key}/video.mp4` },
    });
    const read = await tx.lesson.create({
      data: { ...base, position: 2, title: reading, kind: "READING", assetKey: `${key}/guide.pdf` },
    });
    lessons.push(watch.id, read.id);
    await tx.resource.create({
      data: {
        lessonId: watch.id,
        title: `${title} · exercise files`,
        assetKey: `${key}/practice.zip`,
      },
    });
  }
  return { ...course, lessons };
}

export async function addSqlQuiz(tx: Prisma.TransactionClient, courseId: string) {
  const section = await tx.section.create({
    data: { courseId, title: "Knowledge check", position: 3 },
  });
  const lesson = await tx.lesson.create({
    data: {
      courseId,
      sectionId: section.id,
      position: 1,
      kind: "QUIZ",
      title: "Filtering, joins and totals",
      passingPercent: 75,
    },
  });
  for (const [i, [prompt, choices, answers]] of quiz.entries()) {
    await tx.quizQuestion.create({
      data: {
        lessonId: lesson.id,
        position: i + 1,
        prompt,
        mode: answers.length > 1 ? "MULTIPLE" : "SINGLE",
        options: {
          create: choices.map((text, j) => ({
            text,
            position: j + 1,
            isCorrect: answers.includes(j),
          })),
        },
      },
    });
  }
  return { id: lesson.id, total: quiz.length, passingPercent: lesson.passingPercent! };
}
