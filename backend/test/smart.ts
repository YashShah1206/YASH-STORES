import { test } from 'node:test';
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import sharp from 'sharp';
import type { Request } from './product-options.js';

export async function smartTests(base: string, request: Request, owner: string, billing: string) {
  await test('Phase 3: dashboard, reports, CSV/PDF exports, notifications, sync, voice parse & image match', async () => {
    // Dashboard calculation check (OWNER gets profit, inventory value, supplier dues)
    const dash = await request('GET', '/reports/dashboard?period=today', 200, owner);
    assert.ok(typeof dash.salesPaise === 'number');
    assert.ok(typeof dash.grossProfitPaise === 'number');
    assert.ok(typeof dash.netProfitPaise === 'number');
    assert.ok(typeof dash.expensesPaise === 'number');
    assert.ok(dash.accountingNote.includes('Gross profit'));

    // BILLING should NOT see profit / inventory value / supplier outstanding
    const bDash = await request('GET', '/reports/dashboard?period=today', 200, billing);
    assert.equal(bDash.grossProfitPaise, undefined);
    assert.equal(bDash.netProfitPaise, undefined);
    assert.equal(bDash.inventoryValuePaise, undefined);

    // Reports & permissions
    for (const rType of ['daily', 'weekly', 'monthly', 'yearly', 'products', 'customers', 'purchases', 'expenses', 'profit', 'stock', 'movements', 'payments', 'outstanding', 'users']) {
      const rep = await request('GET', `/reports/${rType}?period=month`, 200, owner);
      assert.ok(Array.isArray(rep.headers));
      assert.ok(Array.isArray(rep.rows));
    }
    await request('GET', '/reports/profit?period=today', 403, billing);

    // Real CSV export
    const csvRes = await fetch(base + '/reports/stock/export?format=csv', {
      headers: { Authorization: 'Bearer ' + owner },
    });
    assert.equal(csvRes.status, 200);
    assert.ok((csvRes.headers.get('content-type') ?? '').includes('text/csv'));
    const csvText = await csvRes.text();
    assert.ok(csvText.includes('Product,SKU,Stock'));

    // Real PDF export
    const pdfRes = await fetch(base + '/reports/stock/export?format=pdf', {
      headers: { Authorization: 'Bearer ' + owner },
    });
    assert.equal(pdfRes.status, 200);
    assert.ok((pdfRes.headers.get('content-type') ?? '').includes('application/pdf'));
    const pdfBytes = Buffer.from(await pdfRes.arrayBuffer());
    assert.equal(pdfBytes.subarray(0, 8).toString('utf8'), '%PDF-1.4');

    // Notifications & Preferences
    const prefs = await request('PATCH', '/notifications/preferences', 200, billing, {
      lowStock: true,
      dailySummary: true,
    });
    assert.equal(prefs.lowStock, true);
    const alerts = await request('GET', '/notifications', 200, owner);
    assert.ok(Array.isArray(alerts));
    assert.ok(alerts.some((a: any) => a.type === 'DAILY_SUMMARY'));

    // Multi-device sync log & history
    const syncId = randomUUID();
    await request('POST', '/sync/log', 201, billing, {
      invoiceId: syncId,
      status: 'CONFLICT',
      message: 'Stock insufficient on server',
    });
    const history = await request('GET', '/sync/history', 200, owner);
    assert.ok(history.some((h: any) => h.invoiceId === syncId && h.status === 'CONFLICT'));

    // Voice parse helper: English, Hindi, Gujarati & mixed-language multi-item
    const voice = await request('POST', '/smart/voice-parse', 200, billing, {
      text: 'Add five boxes of Sample Masala and two bags of Phase2 Rice',
    });
    assert.equal(voice.requiresConfirmation, true);
    assert.equal(voice.items.length, 2);
    assert.equal(voice.items[0].quantity, 5);
    assert.equal(voice.items[1].quantity, 2);

    const mixedVoice = await request('POST', '/smart/voice-parse', 200, billing, {
      text: 'Sample Masala ke paanch box aur Phase2 Rice ના બે bag add કરો',
    });
    assert.equal(mixedVoice.requiresConfirmation, true);
    assert.equal(mixedVoice.items.length, 2);
    assert.equal(mixedVoice.items[0].quantity, 5);
    assert.equal(mixedVoice.items[1].quantity, 2);

    // Local image matching (grayscale fingerprint, no external paid AI API)
    const probe = (
      await sharp({ create: { width: 40, height: 40, channels: 3, background: 'red' } })
        .png()
        .toBuffer()
    ).toString('base64');
    const matched = await request('POST', '/smart/match-image', 200, billing, { image: probe });
    assert.equal(matched.requiresConfirmation, true);
    assert.ok(Array.isArray(matched.matches));
  });
}
