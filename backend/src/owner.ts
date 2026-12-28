import 'reflect-metadata';
import { createInterface } from 'node:readline/promises';
import { Readable, Writable } from 'node:stream';
import { pathToFileURL } from 'node:url';
import { plainToInstance } from 'class-transformer';
import { validate } from 'class-validator';
import { Database } from './db.js';
import { Account, createAccount } from './users.js';

export async function promptForOwner(db: Database, input: Readable, destination: Writable) {
  let hidden = false;
  const output = new Writable({
    write(chunk, _enc, done) {
      if (!hidden) destination.write(chunk);
      done();
    },
  });
  const terminal = createInterface({ input, output, terminal: true });
  async function secret(label: string) {
    destination.write(label);
    hidden = true;
    try {
      return await terminal.question('');
    } finally {
      hidden = false;
      destination.write('\n');
    }
  }
  try {
    if (await db.user.findFirst({ where: { role: 'OWNER' } })) {
      destination.write('An owner already exists. Sign in with that account.\n');
      return;
    }
    const username = await terminal.question(
      'Owner login (3–40 letters, digits, dot, dash or underscore) > ',
    );
    const displayName = await terminal.question('Display name > ');
    const password = await secret('Password (12–128 characters, hidden) > ');
    if (password !== (await secret('Confirm password > '))) throw new Error('Passwords do not match.');
    const account = plainToInstance(Account, { username, displayName, password });
    const errors = await validate(account);
    if (errors.length)
      throw new Error('Please correct ' + errors.map((e) => e.property).join(', ') + ' and try again.');
    await createAccount(db, account);
    destination.write('Owner created. Sign in with ' + account.username.toLowerCase() + '.\n');
  } finally {
    terminal.close();
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const db = new Database();
  try {
    await promptForOwner(db, process.stdin, process.stdout);
  } catch (error) {
    console.error(
      error instanceof Error && error.name === 'Error'
        ? error.message
        : 'Could not create owner. Check database setup.',
    );
    process.exitCode = 1;
  } finally {
    await db.$disconnect();
  }
}
