import { test } from 'node:test';
import assert from 'node:assert/strict';
import sharp from 'sharp';

export type Request = (
  method: string,
  path: string,
  status: number,
  token?: string,
  body?: object,
) => Promise<any>;
export async function productTests(base: string, request: Request, owner: string, billing: string) {
  const fields = {
    name: 'Sample Masala',
    sku: 'ZX01',
    barcode: '0012337',
    minStock: 10,
    purchasePaise: 600,
    sellingPaise: 1100,
    wholesalePaise: 1000,
    aliases: ['  Little   Pack ', 'મસાલો'],
    packs: [
      { unit: 'Box', factor: 50 },
      { unit: 'Carton', factor: 1000 },
    ],
    rates: [
      { unit: 'Box', minimum: 6, pricePaise: 48000 },
      { unit: 'Box', minimum: 21, pricePaise: 46000 },
      { unit: 'Box', minimum: 1, pricePaise: 45200, retailer: 'Shop 3' },
    ],
  };
  const product = { ...fields, baseUnit: 'Packet', openingStock: 5000 };
  const upload = (
    await sharp({ create: { width: 40, height: 40, channels: 3, background: 'red' } })
      .png()
      .toBuffer()
  ).toString('base64');
  let id: string, photoId: string;
  await test('save aliases, barcode, packs, price tiers and private photos with the master product', async () => {
    const saved = await request('POST', '/products', 201, owner, {
      ...product,
      uploads: [upload, upload],
    });
    id = saved.id;
    photoId = saved.photos[0].id;
    assert.equal(saved.photos.length, 2);
    assert.ok(!saved.photos[0].data);
    for (const q of ['little pack', 'LITTLE', 'મસાલો', '0012337', 'ZX01']) {
      const result = await request('GET', '/products?q=' + encodeURIComponent(q), 200, billing);
      assert.equal(result.total, 1);
      assert.equal(result.items[0].id, id);
      assert.equal(result.items[0].rates.length, 2);
      assert.equal(result.items[0].purchasePaise, undefined);
    }
    const path = '/products/' + id + '/photos/' + photoId;
    await request('GET', path, 401);
    const image = await fetch(base + path, { headers: { Authorization: 'Bearer ' + billing } });
    assert.equal(image.headers.get('content-type'), 'image/jpeg');
    assert.equal((await sharp(Buffer.from(await image.arrayBuffer())).metadata()).width, 40);
    await request('GET', '/products/' + id + '/prices', 403, billing);
    const results = await request('GET', '/products?q=Masalaa', 200, owner);
    assert.equal(results.total, 0);
    assert.equal(results.suggestions[0].id, id);
  });
  await test('duplicates across names, aliases, SKUs and barcodes roll back, invalid options rejected', async () => {
    const other = { ...product, name: 'Different', sku: 'X99', barcode: '1100000', aliases: [] };
    for (const change of [
      { name: 'LITTLE pack' },
      { aliases: ['zx01'] },
      { barcode: '0012337' },
      { aliases: ['  SAMPLE Masala '] },
    ]) {
      await request('POST', '/products', 409, owner, { ...other, ...change });
    }
    for (const change of [
      { packs: [{ unit: 'Packet', factor: 5 }] },
      { packs: [{ unit: 'Box', factor: 0 }] },
      { uploads: ['broken'] },
      { aliases: [' '] },
      { rates: [{ unit: 'Bag', minimum: 1, pricePaise: 15 }] },
    ]) {
      await request('POST', '/products', 400, owner, { ...other, ...change });
    }
    const summary = await request('GET', '/products/summary', 200, owner);
    assert.deepEqual(summary, {
      total: 1,
      out: 0,
      low: 0,
      valuePaise: '3000000',
      sales: '0',
      unpaid: '0',
      bills: 0,
    });
    assert.equal((await request('GET', '/products/summary', 200, billing)).valuePaise, undefined);
    assert.equal((await request('GET', '/products?stock=low', 200, billing)).total, 0);
  });
  await test('5 cartons less 2 cartons, 3 boxes and 10 packets previews 2840 remaining without posting', async () => {
    const quote = (lines: object[], options = {}, status = 200, token = billing) =>
      request('POST', '/products/' + id + '/quote', status, token, { lines, ...options });
    const result = await quote([
      { unit: 'Carton', quantity: 2 },
      { unit: 'Box', quantity: 3 },
      { unit: 'Packet', quantity: 10 },
    ]);
    assert.equal(result.baseQuantity, 2160);
    assert.equal(result.remaining, 2840);
    assert.equal(result.totalPaise, 2160000);
    for (const [quantity, expected] of [
      [5, 50000],
      [6, 48000],
      [20, 48000],
      [21, 46000],
    ] as const) {
      assert.equal((await quote([{ unit: 'box', quantity }])).lines[0].pricePaise, expected);
    }
    assert.equal(
      (await quote([{ unit: 'box', quantity: 8 }], { retailer: 'shop 3' })).totalPaise,
      361600,
    );
    assert.equal((await quote([{ unit: 'box', quantity: 8 }], { mode: 'SELLING' })).totalPaise, 440000);
    const custom = [{ unit: 'Box', quantity: 2, overridePaise: 49999 }];
    await quote(custom, {}, 403);
    assert.equal((await quote(custom, {}, 200, owner)).totalPaise, 99998);
    await quote([{ unit: 'Box', quantity: -2 }], {}, 400);
    await quote(
      [
        { unit: 'Box', quantity: 1 },
        { unit: 'box', quantity: 2 },
      ],
      {},
      400,
    );
    await quote([{ unit: 'Unlisted', quantity: 3 }], {}, 400);
    assert.equal((await request('GET', '/products/' + id, 200, owner)).stock, 5000);
  });
  await test('edits retain previous prices and reject stale alias or image changes', async () => {
    const path = '/products/' + id;
    const update = {
      ...fields,
      active: true,
      version: 1,
      photoIds: [photoId],
      aliases: ['Short name'],
      sellingPaise: 1250,
    };
    await request('PUT', path, 403, billing, update);
    const updated = await request('PUT', path, 200, owner, update);
    assert.equal(updated.photos.length, 1);
    await request('PUT', path, 409, owner, update);
    assert.equal((await request('GET', '/products?q=little', 200, billing)).total, 0);
    const changes = await request('GET', path + '/prices', 200, owner);
    assert.equal(changes.length, 2);
    assert.equal(changes[1].snapshot.sellingPaise, 1100);
    assert.equal((await request('GET', path + '/movements', 200, owner)).length, 1);
  });
}
