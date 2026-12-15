import "server-only";

import { PrismaPg } from "@prisma/adapter-pg";
import { PrismaClient } from "@/generated/prisma/client";

function createClient() {
  const connectionString = process.env.DATABASE_URL;
  if (!connectionString) {
    throw new Error("Set DATABASE_URL in .env before using the database.");
  }

  const adapter = new PrismaPg({ connectionString, connectionTimeoutMillis: 5000 });
  return new PrismaClient({ adapter });
}

// Hot reload can re-evaluate a module. Reuse the pool within this server process.
// Lazy initialization keeps static pages and offline builds independent of Postgres.
const runtime = globalThis as typeof globalThis & { lmsDb?: PrismaClient };

export function getDb() {
  return (runtime.lmsDb ??= createClient());
}
