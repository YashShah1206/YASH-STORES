import { existsSync, mkdirSync, readFileSync, writeFileSync, readdirSync, unlinkSync } from 'node:fs';
import { randomBytes } from 'node:crypto';
import { join, resolve } from 'node:path';
import { spawnSync } from 'node:child_process';
import { pathToFileURL } from 'node:url';
import pg from 'pg';

const directory = resolve('../.local');
const cluster = join(directory, 'pgdata');
const configPath = join(directory, 'database.json');
const randomSecret = () => randomBytes(40).toString('hex');

function executable(name) {
  if (process.env.PG_BIN) return join(process.env.PG_BIN, name);
  if (process.platform !== 'win32') return name;
  const root = join(process.env.ProgramFiles, 'PostgreSQL');
  if (existsSync(root)) {
    const versions = readdirSync(root)
      .filter((v) => /^\d+$/.test(v))
      .sort((a, b) => Number(b) - Number(a));
    const version = existsSync(join(cluster, 'PG_VERSION'))
      ? readFileSync(join(cluster, 'PG_VERSION'), 'utf8').trim()
      : versions[0];
    if (version) return join(root, version, 'bin', name + '.exe');
  }
  return name;
}

function pgCommand(name, args) {
  // A background server on Windows can keep inherited pipes open indefinitely.
  const stdio = args[0] === 'start' ? 'ignore' : 'pipe';
  const result = spawnSync(executable(name), args, { stdio, encoding: 'utf8', windowsHide: true });
  if (result.error) throw result.error;
  if (result.status !== 0) throw new Error(result.stderr || result.stdout || name + ' failed');
  return result.stdout;
}

export function localConfig() {
  const secrets = JSON.parse(readFileSync(configPath, 'utf8'));
  const host = '127.0.0.1';
  const port = 55439;
  return {
    admin: {
      host,
      port,
      database: 'postgres',
      user: 'store_local_admin',
      password: secrets.admin,
      connectionTimeoutMillis: 5000,
    },
    appPassword: secrets.app,
    url: 'postgresql://store_app:' + secrets.app + '@' + host + ':' + port + '/yash_stores',
  };
}

export async function start() {
  mkdirSync(directory, { recursive: true });
  if (!existsSync(configPath)) {
    if (existsSync(cluster) || existsSync('.env'))
      throw new Error('Existing .env or data found. Use the manual database instructions.');
    writeFileSync(configPath, JSON.stringify({ admin: randomSecret(), app: randomSecret() }), {
      flag: 'wx',
      mode: 0o600,
    });
  }
  const { admin, appPassword, url } = localConfig();
  if (!existsSync(join(cluster, 'PG_VERSION'))) {
    const temporary = join(directory, 'init-' + randomSecret());
    writeFileSync(temporary, admin.password + '\n', { flag: 'wx', mode: 0o600 });
    try {
      pgCommand('initdb', [
        '-D',
        cluster,
        '-U',
        admin.user,
        '--encoding=UTF8',
        '--locale=C',
        '--auth=scram-sha-256',
        '--pwfile=' + temporary,
      ]);
    } finally {
      unlinkSync(temporary);
    }
  }
  if (!existsSync(join(cluster, 'postmaster.pid'))) {
    pgCommand('pg_ctl', [
      'start',
      '-D',
      cluster,
      '-l',
      join(directory, 'postgres.log'),
      '-o',
      '-h 127.0.0.1 -p ' + admin.port,
      '-w',
    ]);
  }
  const db = new pg.Client(admin);
  await db.connect();
  try {
    if (!(await db.query("SELECT 1 FROM pg_roles WHERE rolname='store_app'")).rowCount) {
      if (!/^[a-f0-9]{80}$/.test(appPassword)) throw new Error('Invalid development config');
      await db.query("CREATE ROLE store_app LOGIN PASSWORD '" + appPassword + "'");
    }
    if (!(await db.query("SELECT 1 FROM pg_database WHERE datname='yash_stores'")).rowCount) {
      await db.query('CREATE DATABASE yash_stores OWNER store_app');
    }
  } finally {
    await db.end();
  }
  if (!existsSync('.env')) {
    writeFileSync(
      '.env',
      ['DATABASE_URL=' + url, 'JWT_SECRET=' + randomSecret(), 'PORT=3000', 'HOST=127.0.0.1', ''].join(
        '\n',
      ),
      { flag: 'wx', mode: 0o600 },
    );
  }
  if (
    !readFileSync('.env', 'utf8')
      .split(/\r?\n/)
      .includes('DATABASE_URL=' + url) ||
    (process.env.DATABASE_URL && process.env.DATABASE_URL !== url)
  ) {
    throw new Error('A different DATABASE_URL is configured. Local setup stopped before migrations.');
  }
  console.log('Local PostgreSQL ready on 127.0.0.1:' + admin.port);
}

if (import.meta.url === pathToFileURL(process.argv[1]).href) {
  if (process.argv[2] === 'start') await start();
  else if (process.argv[2] === 'stop') {
    if (existsSync(join(cluster, 'postmaster.pid')))
      pgCommand('pg_ctl', ['stop', '-D', cluster, '-m', 'fast', '-w']);
    console.log('Local development cluster stopped.');
  } else throw new Error('Expected start or stop');
}
