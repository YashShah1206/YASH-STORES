import { INestApplication } from '@nestjs/common';
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { randomBytes } from 'node:crypto';
import { PassThrough } from 'node:stream';
import { promptForOwner } from '../src/owner.js';
import { Database } from '../src/db.js';
import { createAccount } from '../src/users.js';
import { productTests } from './product-options.js';
import { salesTests } from './sales.js';
import { operationsTests } from './operations.js';
import { smartTests } from './smart.js';
import { udhaarTests } from './udhaar.js';
import { fractionalStockTests } from './fractional-stock.js';

export async function runTests(app: INestApplication) {
  const base = (await app.getUrl()) + '/api/v1';
  const db = app.get(Database);
  const password = randomBytes(16).toString('hex');
  const account = { username: 'owner', password, displayName: 'Test owner' };
  await test(
    'interactive bootstrap creates one owner without printing the password',
    { timeout: 10000 },
    async () => {
      const input = new PassThrough();
      const output = new PassThrough();
      const replies = [account.username, account.displayName, password, password];
      let printed = '';
      let index = 0;
      output.on('data', (chunk: Buffer) => {
        const text = chunk.toString();
        printed += text;
        if (text.includes(' > ') && index < replies.length) {
          const answer = replies[index++];
          setImmediate(() => input.write(answer + '\r'));
        }
      });
      await promptForOwner(db, input, output);
      assert.equal(index, 4);
      assert.ok(!printed.includes(password));
      assert.ok(printed.includes('Owner created.'));
      await promptForOwner(db, input, output);
      assert.ok(printed.includes('already exists'));
      input.end();
      output.end();
    },
  );
  const owner = await db.user.findFirstOrThrow({ where: { role: 'OWNER' } });
  async function request(method: string, path: string, status: number, token?: string, body?: object) {
    const response = await fetch(base + path, {
      method,
      headers: {
        'Content-Type': 'application/json',
        ...(token && { Authorization: 'Bearer ' + token }),
      },
      body: body && JSON.stringify(body),
    });
    const obj = response.status === 204 ? null : ((await response.json()) as any);
    assert.equal(
      response.status,
      status,
      method + ' ' + path + ' got ' + response.status + ' ' + (obj?.message ?? ''),
    );
    assert.ok(!JSON.stringify(obj).includes('passwordHash'));
    assert.ok(!JSON.stringify(obj).includes('refreshHash'));
    return obj;
  }
  const login = (username: string, device = 'Phone') =>
    request('POST', '/auth/login', 200, undefined, { username, password, device });
  let token!: string;
  let admin: string;
  let billing!: string;
  let viewer: string;
  let staffId: string;
  let rootId: string;
  let childId: string;
  let productId: string;

  await test('health, swagger docs, private routes, validation and single-owner constraint', async () => {
    assert.equal((await request('GET', '/health', 200)).status, 'ok');
    const rootUrl = await app.getUrl();
    const docsUi = await fetch(rootUrl + '/api/docs');
    assert.equal(docsUi.status, 200);
    const docsJson = await fetch(rootUrl + '/api/docs-json');
    assert.equal(docsJson.status, 200);
    const spec = (await docsJson.json()) as { openapi?: string; paths?: Record<string, unknown> };
    assert.ok(spec.openapi);
    assert.ok(spec.paths?.['/api/v1/health']);
    assert.ok(spec.paths?.['/api/v1/auth/login']);
    assert.ok(spec.paths?.['/api/v1/products']);
    await request('GET', '/products', 401);
    await request('POST', '/auth/login', 400, undefined, { username: 'owner', password });
    await request('POST', '/auth/login', 401, undefined, {
      username: 'owner',
      password: 'wrong',
      device: 'A',
    });
    await assert.rejects(createAccount(db, { ...account, username: 'second' }), { code: 'P2002' });
    assert.notEqual(
      (await db.user.findUniqueOrThrow({ where: { id: owner.id } })).passwordHash,
      password,
    );
  });

  await test('two phones, single use refresh, wrong token type and device revocation', async () => {
    const one = await login('OWNER', 'Phone A');
    const two = await login('owner', 'Phone B');
    token = two.accessToken;
    await request('GET', '/auth/me', 401, one.refreshToken);
    const sessions = await request('GET', '/auth/sessions', 200, token);
    assert.equal(sessions.length, 2);
    const rotate = (status: number) =>
      request('POST', '/auth/refresh', status, undefined, { refreshToken: one.refreshToken });
    const rotated = await rotate(200);
    assert.notEqual(rotated.refreshToken, one.refreshToken);
    await rotate(401);
    await request('DELETE', '/auth/sessions/' + one.sessionId, 204, token);
    await request('GET', '/auth/me', 401, rotated.accessToken);
    await request('POST', '/auth/refresh', 401, undefined, { refreshToken: rotated.refreshToken });
    assert.equal((await request('GET', '/auth/me', 200, token)).id, owner.id);
  });

  await test('only the owner manages users and nobody can add another owner', async () => {
    const staff = async (role: string, status = 201) =>
      request('POST', '/users', status, token, {
        username: 'test_' + role,
        displayName: role,
        role,
        password,
      });
    await staff('OWNER', 400);
    await request('PATCH', '/users/' + owner.id, 400, token, { active: false, version: 1 });
    await staff('ADMIN');
    await staff('BILLING');
    staffId = (await staff('VIEWER')).id;
    admin = (await login('test_admin')).accessToken;
    billing = (await login('test_billing')).accessToken;
    viewer = (await login('test_viewer')).accessToken;
    assert.equal((await request('GET', '/users', 200, token)).length, 4);
    await request('GET', '/users', 403, admin);
    await request('GET', '/users/activity', 403, viewer);
    await request('POST', '/categories', 403, billing, { name: 'Example' });
    await request('POST', '/products', 403, viewer, {});
  });

  await test('normalized category uniqueness, valid nesting and stale edit rejection', async () => {
    const create = (name: string, parentId?: string, status = 201) =>
      request('POST', '/categories', status, admin, { name, parentId });
    rootId = (await create('Dry Goods')).id;
    await create(' dry   GOODS ', undefined, 409);
    childId = (await create('Bulk', rootId)).id;
    await create('Third level', childId, 400);
    await create('bulk', rootId, 409);
    await request('PATCH', '/categories/' + childId, 200, token, { name: 'Bulk pack', version: 1 });
    await request('PATCH', '/categories/' + childId, 409, token, { name: 'Old', version: 1 });
    assert.equal((await request('GET', '/categories', 200, billing)).length, 2);
  });

  const fields = () => ({
    name: 'Sample Pack',
    sku: 'qa-01',
    brand: 'Sample Co',
    minStock: 5,
    categoryId: childId,
    purchasePaise: 1055,
    wholesalePaise: 1100,
    sellingPaise: 1250,
  });
  const product = () => ({ ...fields(), baseUnit: 'packet', openingStock: 120 });
  await test('opening stock and movement post together, duplicates do not alter the balance', async () => {
    const create = (body: object, status: number) => request('POST', '/products', status, admin, body);
    await create({ ...product(), openingStock: -1 }, 400);
    await create({ ...product(), purchasePaise: 1.1 }, 400);
    await create({ ...product(), openingStock: null }, 400);
    await create({ ...product(), sku: '   ' }, 400);
    const saved = await create(product(), 201);
    assert.equal(saved.sku, 'QA-01');
    productId = saved.id;
    await create({ ...product(), name: ' sample   PACK ', sku: 'NEXT' }, 409);
    await create({ ...product(), name: 'Other', sku: 'Qa-01' }, 409);
    assert.equal(await db.product.count(), 1);
    const ledger = await request('GET', '/products/' + productId + '/movements', 200, token);
    assert.equal(ledger.length, 1);
    assert.equal(ledger[0].delta, 120);
    assert.equal(ledger[0].reference, productId);
    assert.equal(ledger[0].reason, 'OPENING');
    assert.equal(ledger[0].userId, (await request('GET', '/auth/me', 200, admin)).id);
  });

  await test('partial search, permissions, paging and parent category filter', async () => {
    assert.equal(
      (await request('GET', '/products?q=&status=active&offset=0&limit=30', 200, token)).total,
      1,
    );
    for (const q of ['mple', 'qa-0', 'Co']) {
      const list = await request(
        'GET',
        '/products?limit=1&categoryId=' + rootId + '&q=' + q,
        200,
        billing,
      );
      assert.equal(list.total, 1);
      assert.equal(list.items[0].stock, 120);
      assert.equal(list.items[0].purchasePaise, undefined);
    }
    assert.equal((await request('GET', '/products?q=%25', 200, token)).total, 0);
    assert.equal((await request('GET', '/products/' + productId, 200, viewer)).purchasePaise, undefined);
    await request('GET', '/products?limit=101', 400, token);
    await request('GET', '/products/' + productId + '/movements', 403, viewer);
  });

  await test('two concurrent product edits produce one winner, no stock overwrite', async () => {
    const path = '/products/' + productId;
    const body = { ...fields(), active: true, version: 1 };
    await request('PUT', path, 400, token, { ...body, stock: 999 });
    await request('PUT', path, 400, token, { ...body, baseUnit: 'box' });
    const update = (auth: string, minStock: number) =>
      fetch(base + path, {
        method: 'PUT',
        headers: { Authorization: 'Bearer ' + auth, 'Content-Type': 'application/json' },
        body: JSON.stringify({ ...body, minStock }),
      });
    const responses = await Promise.all([update(token, 9), update(admin, 12)]);
    assert.deepEqual(responses.map((r) => r.status).sort(), [200, 409]);
    const current = await request('GET', path, 200, token);
    assert.equal(current.version, 2);
    assert.equal(current.stock, 120);
    await request('PUT', path, 200, token, { ...body, version: 2, active: false });
    assert.equal((await request('GET', '/products', 200, viewer)).total, 0);
    assert.equal((await request('GET', '/products?status=archived', 200, token)).total, 1);
    assert.equal(await db.stockMovement.count(), 1);
  });

  await test('disabling user revokes sessions, logout and audit history', async () => {
    await request('PATCH', '/users/' + staffId, 200, token, { active: false, version: 1 });
    await request('GET', '/auth/me', 401, viewer);
    await request('POST', '/auth/login', 401, undefined, {
      username: 'test_viewer',
      password,
      device: 'other',
    });
    await request('POST', '/auth/logout', 204, admin);
    await request('GET', '/auth/me', 401, admin);
    const history = await request('GET', '/users/activity', 200, token);
    assert.ok(
      history.some((row: any) => row.action === 'PRODUCT_CREATED' && row.session.device === 'Phone'),
    );
    assert.equal(await db.auditEvent.count({ where: { action: 'PRODUCT_UPDATED' } }), 2);
  });
  await productTests(base, request, token, billing);
  await salesTests(base, request, token, billing);
  await operationsTests(base, request, token, billing);
  await smartTests(base, request, token, billing);
  await udhaarTests(base, request, token, billing);
  await fractionalStockTests(request, token, billing);
}
