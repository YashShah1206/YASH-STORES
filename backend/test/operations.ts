import { test } from 'node:test';
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import sharp from 'sharp';
import type { Request } from './product-options.js';

export async function operationsTests(
  base: string,
  request: Request,
  owner: string,
  billing: string,
) {
  await test('Phase 2: customer, supplier, purchase, sale, returns, cancel, stock adjust & expenses', async () => {
    // 1. Create product with 0 opening stock and Box = 10 base units
    const product = await request('POST', '/products', 201, owner, {
      name: 'Phase2 Rice',
      sku: 'P2-RICE',
      baseUnit: 'kg',
      openingStock: 0,
      minStock: 10,
      purchasePaise: 5000,
      sellingPaise: 6500,
      wholesalePaise: 6000,
      packs: [{ unit: 'bag', factor: 10 }],
    });
    assert.equal(product.stock, 0);

    // 2. Create customer with credit limit and opening balance
    const customer = await request('POST', '/customers', 201, billing, {
      name: 'Patel Kirana',
      code: 'patel-k',
      ownerName: 'Ramesh Patel',
      phone: '9876543210',
      creditLimitPaise: 500000, // ₹5,000
      openingBalancePaise: 50000, // ₹500
    });
    assert.equal(customer.openingBalancePaise, 50000);

    // 3. Create supplier and purchase 10 bags (= 100 kg) at ₹450/bag = ₹4,500, paid ₹2,000
    const supplier = await request('POST', '/suppliers', 201, owner, {
      name: 'Agro Mills',
      code: 'agro-1',
      contactName: 'Suresh',
      openingBalancePaise: 10000, // ₹100
    });
    const purchase = await request('POST', '/purchases', 201, owner, {
      id: randomUUID(),
      supplierId: supplier.id,
      supplierInvoice: 'SUP-101',
      lines: [{ productId: product.id, unit: 'bag', quantity: 10, unitPricePaise: 45000 }],
      method: 'CASH',
      paidPaise: 200000,
    });
    assert.equal(purchase.totalPaise, 450000);
    assert.equal(purchase.duePaise, 250000);

    // Verify stock increased to 100 kg
    const afterPurchase = await request('GET', '/products/' + product.id, 200, owner);
    assert.equal(afterPurchase.stock, 100);

    // 4. Create sales invoice for 3 bags (= 30 kg) at ₹600/bag = ₹1,800, paid ₹800 -> due ₹1,000
    const invoice = await request('POST', '/invoices', 201, billing, {
      id: randomUUID(),
      customerId: customer.id,
      mode: 'WHOLESALE',
      items: [{ productId: product.id, version: afterPurchase.version, lines: [{ unit: 'bag', quantity: 3 }] }],
      expectedPaise: 180000,
      method: 'CASH',
      paidPaise: 80000,
    });
    assert.equal(invoice.totalPaise, 180000);
    assert.equal(invoice.duePaise, 100000);

    // Verify stock deducted to 70 kg
    assert.equal((await request('GET', '/products/' + product.id, 200, owner)).stock, 70);

    // Check customer ledger: opening 500 + invoice 1800 - payment 800 = 1500 (150000 paise)
    const cLedger1 = await request('GET', '/customers/' + customer.id + '/ledger', 200, billing);
    assert.equal(cLedger1.balancePaise, '150000');

    // 5. Sales return of 1 bag (= 10 kg, ₹600)
    const sRet = await request('POST', '/invoices/' + invoice.id + '/returns', 201, billing, {
      id: randomUUID(),
      reason: 'Damaged bag',
      lines: [{ productId: product.id, unit: 'bag', quantity: 1 }],
    });
    assert.equal(sRet.totalPaise, 60000);
    assert.equal((await request('GET', '/products/' + product.id, 200, owner)).stock, 80);

    // Customer payment of ₹400 -> balance becomes 1500 - 600 - 400 = ₹500 (opening balance)
    await request('POST', '/customers/' + customer.id + '/payments', 201, billing, {
      id: randomUUID(),
      amountPaise: 40000,
      method: 'UPI',
      notes: 'UPI collection',
    });
    const cLedger2 = await request('GET', '/customers/' + customer.id + '/ledger', 200, billing);
    assert.equal(cLedger2.balancePaise, '50000');

    // 6. Purchase return of 1 bag (= 10 kg, ₹450) + supplier payment of ₹500
    await request('POST', '/purchases/' + purchase.id + '/returns', 201, owner, {
      id: randomUUID(),
      reason: 'Quality issue',
      lines: [{ productId: product.id, unit: 'bag', quantity: 1 }],
    });
    assert.equal((await request('GET', '/products/' + product.id, 200, owner)).stock, 70);
    await request('POST', '/suppliers/' + supplier.id + '/payments', 201, owner, {
      id: randomUUID(),
      amountPaise: 50000,
      method: 'BANK',
    });
    // Supplier balance: opening 100 + purchase 4500 - paid 2000 - return 450 - paid 500 = 1650 (165000 paise)
    const sLedger = await request('GET', '/suppliers/' + supplier.id + '/ledger', 200, owner);
    assert.equal(sLedger.balancePaise, '165000');

    // 7. Manual / damaged stock adjustment: 5 kg damaged -> stock 65 kg
    const adjusted = await request('POST', '/products/' + product.id + '/adjust', 201, owner, {
      id: randomUUID(),
      type: 'DAMAGED',
      unit: 'kg',
      quantity: 5,
      reason: 'Torn sack',
    });
    assert.equal(adjusted.stock, 65);

    // 8. Invoice cancellation on a fresh invoice restores stock & reverses ledger
    const inv2 = await request('POST', '/invoices', 201, billing, {
      id: randomUUID(),
      customerId: customer.id,
      mode: 'WHOLESALE',
      items: [{ productId: product.id, version: adjusted.version, lines: [{ unit: 'kg', quantity: 5 }] }],
      expectedPaise: 30000,
      method: 'CREDIT',
      paidPaise: 0,
    });
    assert.equal((await request('GET', '/products/' + product.id, 200, owner)).stock, 60);
    const cancelled = await request('POST', '/invoices/' + inv2.id + '/cancel', 201, owner, {
      reason: 'Entered by mistake',
    });
    assert.equal(cancelled.status, 'CANCELLED');
    assert.equal(cancelled.duePaise, 0);
    assert.equal((await request('GET', '/products/' + product.id, 200, owner)).stock, 65);

    // 9. Expense management with receipt image
    const receiptImg = (
      await sharp({ create: { width: 20, height: 20, channels: 3, background: 'blue' } })
        .png()
        .toBuffer()
    ).toString('base64');
    const expense = await request('POST', '/expenses', 201, billing, {
      category: 'TRANSPORT',
      amountPaise: 25000,
      expenseDate: new Date().toISOString(),
      method: 'CASH',
      description: 'Auto rickshaw freight',
      receiptUpload: receiptImg,
    });
    assert.equal(expense.hasReceipt, true);
    const list = await request('GET', '/expenses?category=TRANSPORT', 200, owner);
    assert.equal(list.length, 1);
    const receiptRes = await fetch(base + '/expenses/' + expense.id + '/receipt', {
      headers: { Authorization: 'Bearer ' + owner },
    });
    assert.equal(receiptRes.status, 200);
    assert.equal(receiptRes.headers.get('content-type'), 'image/jpeg');
  });
}
