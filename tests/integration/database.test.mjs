import assert from "node:assert/strict";
import { readFile, readdir } from "node:fs/promises";
import test from "node:test";
import { PGlite } from "@electric-sql/pglite";

test("migrations preserve course, quiz, discussion and payment rules", async () => {
  // No data directory or DATABASE_URL. A fresh in-memory engine tests the
  // committed SQL in order and leaves the developer's server untouched.
  const db = new PGlite();
  const migrations = new URL("../../prisma/migrations/", import.meta.url);
  try {
    const entries = await readdir(migrations, { withFileTypes: true });
    const names = entries.filter((entry) => entry.isDirectory()).map((entry) => entry.name);
    for (const name of names.sort()) {
      const file = new URL(name + "/migration.sql", migrations);
      await db.exec(await readFile(file, "utf8"));
    }

    const checks = new URL("./database.sql", import.meta.url);
    await db.exec(await readFile(checks, "utf8"));
    const { rows } = await db.query('SELECT id FROM "User" LIMIT 1');
    assert.equal(rows.length, 0, "Fixtures must roll back");
  } finally {
    await db.close();
  }
});
