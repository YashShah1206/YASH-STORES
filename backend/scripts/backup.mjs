import { existsSync, mkdirSync, readdirSync, readFileSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { spawnSync } from 'node:child_process';
import { randomBytes } from 'node:crypto';
import pg from 'pg';
import { localConfig, start } from './database.mjs';

const backupDir = resolve('../.local/backups');
const cluster = resolve('../.local/pgdata');

function pgBin(name) {
  if (process.env.PG_BIN) return join(process.env.PG_BIN, name);
  if (process.platform === 'win32') {
    const root = join(process.env.ProgramFiles || 'C:\\Program Files', 'PostgreSQL');
    if (existsSync(root)) {
      const versions = readdirSync(root)
        .filter((v) => /^\d+$/.test(v))
        .sort((a, b) => Number(b) - Number(a));
      const version = existsSync(join(cluster, 'PG_VERSION'))
        ? readFileSync(join(cluster, 'PG_VERSION'), 'utf8').trim()
        : versions[0];
      if (version) return join(root, version, 'bin', name + '.exe');
    }
  }
  return name;
}

function runBin(name, args, env = process.env) {
  const res = spawnSync(pgBin(name), args, { encoding: 'utf8', env, windowsHide: true });
  if (res.error) throw res.error;
  if (res.status !== 0) throw new Error(res.stderr || res.stdout || `${name} failed`);
  return res.stdout;
}

const cmd = process.argv[2] ?? 'backup';

await start();
const { admin, url } = localConfig();
const dbUrl = process.env.DATABASE_URL || url;

if (cmd === 'backup') {
  mkdirSync(backupDir, { recursive: true });
  const stamp = new Date().toISOString().replace(/[:.]/g, '-');
  const file = join(backupDir, `yash_stores_${stamp}.dump`);
  runBin('pg_dump', ['--format=custom', '--no-owner', '--no-privileges', `--file=${file}`, dbUrl]);
  console.log('Backup created:', file);
} else if (cmd === 'verify') {
  const file = process.argv[3];
  if (!file || !existsSync(file)) throw new Error('Pass path to an existing .dump backup file.');
  const tempDb = 'stores_restore_check_' + randomBytes(6).toString('hex');
  const server = new pg.Client(admin);
  await server.connect();
  try {
    await server.query(`CREATE DATABASE ${tempDb} OWNER store_app`);
    const target = new URL(url);
    target.pathname = '/' + tempDb;
    runBin('pg_restore', ['--no-owner', '--no-privileges', `--dbname=${target.href}`, file]);
    const check = new pg.Client({ connectionString: target.href });
    await check.connect();
    try {
      const tables = await check.query(
        "SELECT count(*)::int AS cnt FROM information_schema.tables WHERE table_schema='public'",
      );
      console.log(`Restore verified into ${tempDb}: ${tables.rows[0].cnt} tables restored.`);
    } finally {
      await check.end();
    }
  } finally {
    await server.query(`DROP DATABASE IF EXISTS ${tempDb}`);
    await server.end();
  }
} else {
  throw new Error('Use: node scripts/backup.mjs backup | verify <file>');
}
