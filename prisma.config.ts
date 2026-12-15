import "dotenv/config";
import { defineConfig } from "prisma/config";

export default defineConfig({
  // The CLI reads the domain files together, with one ordered migration history.
  schema: "prisma",
  migrations: {
    path: "prisma/migrations",
    seed: "tsx prisma/seed.ts",
  },
  // Client generation and static checks also run on machines without a database.
  datasource: { url: process.env.DATABASE_URL },
});
