import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { test } from 'node:test';
import type { Request } from './product-options.js';

export async function fractionalStockTests(request: Request, owner: string, billing: string) {
  await test('Sopari packs share one kilogram balance, sales, prices and returns', async () => {
    const category = await request('POST', '/categories', 201, owner, { name: 'Sopari' });
    const packs = [
      { unit: '250gm', factor: 0.25 },
      { unit: '500gm', factor: 0.5 },
      { unit: '1kg', factor: 1 },
      { unit: '5kg', factor: 5 },
      { unit: '10kg', factor: 10 },
      { unit: '20kg', factor: 20 },
    ];
    const fields = {
      sku: 'SUP-250', name: 'Plain Sopari', minStock: 10, categoryId: category.id,
      purchasePaise: 30000, sellingPaise: 45002, wholesalePaise: 40000, packs,
    };
    const input = { ...fields, baseUnit: 'Kg', openingStock: 100 };
    for (const factor of [0, -1, 0.0001, 0.2501, '0.25']) {
      await request('POST', '/products', 400, owner, { ...input, packs: [{ unit: 'bad', factor }] });
    }
    const product = await request('POST', '/products', 201, owner, input);
    assert.equal(product.stock, 100);
    assert.equal(product.minStock, 10);
    assert.deepEqual(product.packs, packs);
    const path = '/products/' + product.id;
    const stock = async () => (await request('GET', path, 200, billing)).stock;
    const quote = (lines: object[], mode = 'WHOLESALE') =>
      request('POST', path + '/quote', 200, billing, { lines, mode });
    const all = await quote(packs.map(({ unit }) => ({ unit, quantity: 1 })));
    assert.equal(all.baseQuantity, 36.75);
    assert.equal(all.remaining, 63.25);
    assert.equal(all.totalPaise, 1470000);
    assert.equal((await quote([{ unit: '250gm', quantity: 1 }], 'SELLING')).totalPaise, 11251);
    const lines = [{ unit: '250gm', quantity: 1 }, { unit: '500gm', quantity: 1 }];
    const sale = await request('POST', '/invoices', 201, billing, {
      id: randomUUID(), items: [{ productId: product.id, version: product.version, lines }],
      expectedPaise: 30000, method: 'CASH', paidPaise: 30000,
    });
    assert.equal(await stock(), 99.25);
    assert.deepEqual(sale.details.lines.map((l: any) => [l.quantity, l.unit, l.pricePaise]),
      [[1, '250gm', 10000], [1, '500gm', 20000]]);
    await request('POST', '/invoices/' + sale.id + '/returns', 201, billing, {
      id: randomUUID(), reason: 'Unopened', lines: [{ productId: product.id, ...lines[1] }],
    });
    assert.equal(await stock(), 99.75);
    const movements = await request('GET', path + '/movements', 200, owner);
    assert.deepEqual(movements.map((entry: any) => entry.delta).sort((a: number,b: number) => a-b),
      [-0.75, 0.5, 100]);

    const changed = await request('PUT', path, 200, owner, {
      ...fields, active: true, version: product.version,
      packs: [...packs, { unit: '100gm', factor: 0.1 }],
      rates: [{ unit: '250gm', minimum: 1, pricePaise: 9900 }],
    });
    assert.equal(changed.stock, 99.75);
    assert.equal((await quote([{ unit: '250gm', quantity: 2 }])).totalPaise, 19800);
    const adjust = (type: string, unit: string, quantity: number, status = 201) =>
      request('POST', path + '/adjust', status, owner, {
        id: randomUUID(), type, unit, quantity, reason: 'Counted stock',
      });
    assert.equal((await adjust('SET', 'Kg', 10.25)).stock, 10.25);
    assert.equal((await adjust('DECREASE', '250gm', 1)).stock, 10);
    const low = await request('GET', '/products?stock=low&q=SUP-250', 200, billing);
    assert.equal(low.items[0].stock, 10);
    await adjust('DECREASE', '250gm', 0.5, 400);
    await adjust('DECREASE', '250gm', 41, 409);
    await adjust('SET', 'Kg', 0.3);
    const last = [{ unit: '100gm', quantity: 3 }];
    assert.equal((await quote(last)).remaining, 0);
    const invoice = await request('POST', '/invoices', 201, billing, {
      id: randomUUID(), items: [{ productId: product.id, version: changed.version, lines: last }],
      expectedPaise: 12000, method: 'CASH', paidPaise: 12000,
    });
    assert.equal(await stock(), 0);
    await request('POST', '/invoices/' + invoice.id + '/cancel', 201, owner, { reason: 'Cancelled' });
    assert.equal(await stock(), 0.3);

    const supplier = await request('POST', '/suppliers', 201, owner, { name: 'Test mill', code: 'mill-250' });
    const purchase = await request('POST', '/purchases', 201, owner, {
      id: randomUUID(), supplierId: supplier.id, supplierInvoice: 'SOP-1',
      lines: [{ productId: product.id, unit: '250gm', quantity: 1, unitPricePaise: 7500 }],
      method: 'CASH', paidPaise: 7500,
    });
    assert.equal(await stock(), 0.55);
    await request('POST', '/purchases/' + purchase.id + '/returns', 201, owner, {
      id: randomUUID(), reason: 'Unopened', lines: [{ productId: product.id, unit: '250gm', quantity: 1 }],
    });
    assert.equal(await stock(), 0.3);
  });
}
