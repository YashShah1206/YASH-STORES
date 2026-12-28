import { randomBytes } from 'node:crypto';
import { readdirSync, readFileSync } from 'node:fs';
import pg from 'pg';
import { localConfig, start } from './database.mjs';

// The admin connection is always local and only drops the database created here.
await start();
const { admin, url } = localConfig();
const name = 'stores_test_' + randomBytes(10).toString('hex');
const server = new pg.Client(admin);
await server.connect();
await server.query('CREATE DATABASE ' + name + ' OWNER store_app');
const connection = new URL(url);
connection.pathname = '/' + name;
process.env.DATABASE_URL = connection.href;
process.env.JWT_SECRET = randomBytes(48).toString('hex');
let app;
async function cleanup() {
  try {
    await app?.close();
    await server.query('DROP DATABASE ' + name);
  } finally {
    await server.end();
  }
}

async function run() {
  const database = new pg.Client({ connectionString: connection.href });
  await database.connect();
  try {
    for (const file of readdirSync('prisma/migrations')
      .filter((f) => /^\d/.test(f))
      .sort()) {
      await database.query(readFileSync('prisma/migrations/' + file + '/migration.sql', 'utf8'));
    }
  } finally {
    await database.end();
  }

  const { createApp } = await import('../dist/src/app.js');
  app = await createApp();
  await app.listen(0, '127.0.0.1');
  const { runTests } = await import('../dist/test/foundation.js');
  await runTests(app);
}
try {
  await run();
} finally {
  await cleanup();
}
