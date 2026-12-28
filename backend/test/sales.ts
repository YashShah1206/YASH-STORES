import { randomUUID } from 'node:crypto';
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { Request } from './product-options.js';

export async function salesTests(base: string, request: Request, owner: string, billing: string) {
  const create = (sku: string, stock: number, inclusive = false) =>
    request('POST', '/products', 201, owner, {
      name: 'Item ' + sku,
      sku,
      minStock: 0,
      baseUnit: 'unit',
      openingStock: stock,
      purchasePaise: 50,
      wholesalePaise: 100,
      sellingPaise: 120,
      packs: [{ unit: 'box', factor: 10 }],
      hsn: '1234',
      gstBps: 1000,
      inclusive,
    });
  const one = await create('INV001', 1);
  const bulk = await create('INV002', 1000);
  const included = await create('INV003', 100, true);
  const item = (p: any, n: number) => ({
    productId: p.id,
    version: p.version,
    lines: [{ quantity: n, unit: 'unit' }],
  });
  const post = (path: string, data: object, status = 201) =>
    request('POST', path, status, billing, data);
  const stock = async (p: any) => (await request('GET', '/products/' + p.id, 200, owner)).stock;
  const postRaw = (token: string, path: string, body: object) =>
    fetch(base + path, {
      method: 'POST',
      headers: { Authorization: 'Bearer ' + token, 'Content-Type': 'application/json' },
      body: JSON.stringify(body),
    });
  const checkout = { items: [item(one, 1)], expectedPaise: 100, paidPaise: 100, method: 'CASH' };
  await test('two phones cannot sell the same last unit or post partial stock changes', async () => {
    const attempts = await Promise.all(
      [billing, owner].map((t) => postRaw(t, '/invoices', { ...checkout, id: randomUUID() })),
    );
    assert.deepEqual(attempts.map((r) => r.status).sort(), [201, 409]);
    assert.equal(await stock(one), 0);
    const movements = await request('GET', '/products/' + one.id + '/movements', 200, owner);
    assert.equal(movements.filter((m: any) => m.reason === 'SALE').length, 1);
    await post(
      '/invoices',
      {
        ...checkout,
        id: randomUUID(),
        items: [item(bulk, 1), item(one, 1)],
        expectedPaise: 200,
        paidPaise: 200,
      },
      409,
    );
    assert.equal(await stock(bulk), 1000);
    assert.equal((await request('GET', '/invoices', 200, owner)).length, 1);
  });
  await test('same-ID retries, mixed-unit deduction, partial payment and competing collections', async () => {
    const customer = await post('/customers', { name: 'Test Store', code: 'R001' });
    const sale = {
      id: randomUUID(),
      items: [
        {
          productId: bulk.id,
          version: 1,
          lines: [
            { unit: 'box', quantity: 9 },
            { unit: 'unit', quantity: 10 },
          ],
        },
      ],
      customerId: customer.id,
      expectedPaise: 10000,
      method: 'UPI',
      paidPaise: 6000,
    };
    const [a, b] = await Promise.all([post('/invoices', sale), post('/invoices', sale)]);
    assert.equal(a.number, b.number);
    assert.equal(a.payments.length, 1);
    assert.equal(a.costs, undefined);
    assert.equal(a.duePaise, 4000);
    assert.equal(await stock(bulk), 900);
    const customers = () => request('GET', '/customers', 200, billing);
    assert.equal((await customers())[0].outstandingPaise, '4000');
    await post('/invoices', { ...sale, paidPaise: 300 }, 409);
    const path = '/invoices/' + a.id + '/payments';
    const pay = { id: randomUUID(), amountPaise: 1000, method: 'BANK' };
    await post(path, pay);
    await post(path, pay);
    const responses = await Promise.all(
      [owner, billing].map((token) =>
        postRaw(token, path, { ...pay, id: randomUUID(), amountPaise: 3000 }),
      ),
    );
    assert.deepEqual(responses.map((r) => r.status).sort(), [201, 409]);
    assert.equal((await customers())[0].outstandingPaise, '0');
    const final = await request('GET', '/invoices/' + a.id, 200, owner);
    assert.equal(final.duePaise, 0);
    assert.equal(final.payments.length, 3);
    assert.equal(
      final.payments.reduce((s: number, r: any) => s + r.amountPaise, 0),
      10000,
    );
  });
  await test('server totals, discount, illustrative inclusive and exclusive tax arithmetic', async () => {
    const draft = {
      items: [item(bulk, 1), item(included, 11)],
      tax: 'LOCAL',
      sellerGstin: '123456789012345',
      sellerAddress: 'Test shop',
    };
    const preview = await post('/invoices/preview', draft, 200);
    assert.equal(preview.totalPaise, 1210);
    assert.equal(preview.taxablePaise, 1100);
    assert.equal(preview.cgstPaise, 55);
    assert.equal(preview.sgstPaise, 55);
    const split = await post(
      '/invoices/preview',
      { ...draft, tax: 'INTERSTATE', discountPaise: 17 },
      200,
    );
    assert.equal(split.igstPaise, split.taxPaise);
    assert.equal(
      split.lines.reduce((s: number, l: any) => s + l.discountPaise, 0),
      17,
    );
    assert.equal(split.totalPaise, split.taxablePaise + split.taxPaise);
    await post(
      '/invoices',
      { ...draft, id: randomUUID(), method: 'CREDIT', paidPaise: 0, expectedPaise: 1210 },
      400,
    );
    await post(
      '/invoices',
      { ...draft, id: randomUUID(), method: 'CASH', paidPaise: 1, expectedPaise: 1 },
      409,
    );
    const beforeSave = Date.now();
    const gst = await post('/invoices', {
      ...draft,
      id: randomUUID(),
      method: 'CASH',
      paidPaise: 1210,
      expectedPaise: 1210,
    });
    assert.equal(gst.details.lines[0].hsn, '1234');
    // Catch timezone shifts even if the tests run in the middle of a business day.
    const issued = Date.parse(gst.createdAt);
    assert.ok(issued >= beforeSave - 1000 && issued <= Date.now() + 1000);
    assert.equal(gst.duePaise, 0);
    assert.equal(await stock(bulk), 899);
    const today = await request('GET', '/invoices?period=today', 200, owner);
    const summary = await request('GET', '/products/summary', 200, owner);
    assert.equal(today.length, 3);
    assert.equal(summary.bills, 3);
    assert.equal(summary.sales, '11310');
    assert.equal(summary.unpaid, '0');
  });
}
