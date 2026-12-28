import { test } from 'node:test';
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import type { Request } from './product-options.js';

export async function udhaarTests(base: string, request: Request, owner: string, billing: string) {
  await test('Udhaar: ₹25,000 invoice -> ₹10k paid -> ₹15k due -> ₹5k paid -> ₹10k due + PDF & ledger export', async () => {
    // Configure business settings for PDF branding
    const settings = await request('PATCH', '/settings/business', 200, owner, {
      shopName: 'Yash Stores Wholesale',
      address: 'Main Bazaar, Ahmedabad',
      phone: '9876543210',
      defaultTermsDays: 15,
      invoiceTemplate: 'MODERN',
    });
    assert.equal(settings.shopName, 'Yash Stores Wholesale');

    // Create product priced at ₹1,000/unit with 50 stock
    const prod = await request('POST', '/products', 201, owner, {
      name: 'Premium Oil Tin',
      sku: 'OIL-25K',
      baseUnit: 'tin',
      openingStock: 50,
      minStock: 5,
      purchasePaise: 80000,
      sellingPaise: 110000,
      wholesalePaise: 100000, // ₹1,000
    });

    // 1. Create customer
    const cust = await request('POST', '/customers', 201, billing, {
      name: 'Shah Traders',
      code: 'shah-25k',
      ownerName: 'Kiran Shah',
      phone: '9988776655',
      creditLimitPaise: 3000000, // ₹30,000
    });

    // 2 & 3. Create ₹25,000 invoice (25 tins × ₹1,000), receive ₹10,000 immediately
    const inv = await request('POST', '/invoices', 201, billing, {
      id: randomUUID(),
      customerId: cust.id,
      mode: 'WHOLESALE',
      items: [{ productId: prod.id, version: prod.version, lines: [{ unit: 'tin', quantity: 25 }] }],
      expectedPaise: 2500000,
      method: 'CASH',
      paidPaise: 1000000,
    });
    assert.equal(inv.totalPaise, 2500000);
    assert.equal(inv.duePaise, 1500000);
    assert.ok(inv.dueDate);

    // 4. Generate & verify Invoice PDF contains totals and PARTIALLY PAID
    const pdfRes = await fetch(`${base}/invoices/${inv.id}/pdf`, {
      headers: { Authorization: 'Bearer ' + billing },
    });
    assert.equal(pdfRes.status, 200);
    const pdfStr = Buffer.from(await pdfRes.arrayBuffer()).toString('utf8');
    assert.ok(pdfStr.startsWith('%PDF-1.4'));
    assert.ok(pdfStr.includes('25000.00'));
    assert.ok(pdfStr.includes('10000.00'));
    assert.ok(pdfStr.includes('15000.00'));
    assert.ok(pdfStr.includes('PARTIALLY PAID'));

    // 5. Verify customer ledger balance = ₹15,000
    const ledger1 = await request('GET', `/customers/${cust.id}/ledger`, 200, billing);
    assert.equal(ledger1.balancePaise, '1500000');

    // 6. Verify outstanding dashboard shows ₹15,000
    const od = await request('GET', '/reports/outstanding-dashboard', 200, billing);
    assert.ok(od.customers.some((c: any) => c.id === cust.id && c.outstandingPaise === '1500000'));
    assert.ok(od.ageing.d0_30 >= 1500000);

    // 7. Collect another ₹5,000 with reference & notes
    const after5k = await request('POST', `/invoices/${inv.id}/payments`, 201, billing, {
      id: randomUUID(),
      amountPaise: 500000,
      method: 'UPI',
      reference: 'UPI-REF-123',
      notes: 'Second installment',
    });
    assert.equal(after5k.duePaise, 1000000);

    // 8. Verify customer ledger balance = ₹10,000
    const ledger2 = await request('GET', `/customers/${cust.id}/ledger`, 200, billing);
    assert.equal(ledger2.balancePaise, '1000000');

    // 9. Verify real-data dashboard aggregates
    const dash = await request('GET', '/reports/dashboard?period=today', 200, owner);
    assert.ok(dash.paymentsCollectedPaise >= 1500000);
    assert.ok(Array.isArray(dash.salesTrend) && dash.salesTrend.length >= 1);
    assert.ok(Array.isArray(dash.topProducts) && dash.topProducts.length >= 1);
    assert.ok(Array.isArray(dash.topCustomers) && dash.topCustomers.length >= 1);
    assert.ok(dash.ageing);

    // 10. Export customer ledger to PDF & CSV
    const csvRes = await fetch(`${base}/customers/${cust.id}/ledger/export?format=csv`, {
      headers: { Authorization: 'Bearer ' + billing },
    });
    assert.equal(csvRes.status, 200);
    assert.ok((await csvRes.text()).includes('10000.00'));
    const lPdfRes = await fetch(`${base}/customers/${cust.id}/ledger/export?format=pdf`, {
      headers: { Authorization: 'Bearer ' + billing },
    });
    assert.equal(lPdfRes.status, 200);
    assert.ok(Buffer.from(await lPdfRes.arrayBuffer()).toString('utf8').startsWith('%PDF-1.4'));
  });
}
