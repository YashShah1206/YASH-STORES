import {
  BadRequestException,
  Body,
  Controller,
  ForbiddenException,
  Get,
  Header,
  Param,
  Patch,
  Post,
  Query,
  Res,
} from '@nestjs/common';
import { IsBoolean, IsIn, IsOptional, IsString, IsUUID, Length } from 'class-validator';
import { randomUUID } from 'node:crypto';
import type { Response } from 'express';
import { Current, Roles } from './access.js';
import { Actor, Database } from './db.js';
import { Optional } from './validation.js';
import { priceForUnits } from './stock.js';
import { Prisma } from './generated/prisma/client.js';

const IST_OFFSET_MS = 330 * 60 * 1000;

function istDayStart(date: Date): Date {
  const ist = new Date(date.getTime() + IST_OFFSET_MS);
  const startIst = Date.UTC(ist.getUTCFullYear(), ist.getUTCMonth(), ist.getUTCDate());
  return new Date(startIst - IST_OFFSET_MS);
}

function dateRange(period?: string, from?: string, to?: string): { start: Date; end: Date; label: string } {
  const now = new Date();
  const todayStart = istDayStart(now);
  const dayMs = 86400000;
  switch (period ?? 'today') {
    case 'yesterday':
      return { start: new Date(todayStart.getTime() - dayMs), end: todayStart, label: 'yesterday' };
    case 'week':
    case 'last_7_days':
      return {
        start: new Date(todayStart.getTime() - 6 * dayMs),
        end: new Date(todayStart.getTime() + dayMs),
        label: 'last_7_days',
      };
    case 'month': {
      const ist = new Date(now.getTime() + IST_OFFSET_MS);
      const mStart = Date.UTC(ist.getUTCFullYear(), ist.getUTCMonth(), 1) - IST_OFFSET_MS;
      return { start: new Date(mStart), end: new Date(todayStart.getTime() + dayMs), label: 'month' };
    }
    case 'last_month': {
      const ist = new Date(now.getTime() + IST_OFFSET_MS);
      const mEnd = Date.UTC(ist.getUTCFullYear(), ist.getUTCMonth(), 1) - IST_OFFSET_MS;
      const mStart = Date.UTC(ist.getUTCFullYear(), ist.getUTCMonth() - 1, 1) - IST_OFFSET_MS;
      return { start: new Date(mStart), end: new Date(mEnd), label: 'last_month' };
    }
    case 'year': {
      const ist = new Date(now.getTime() + IST_OFFSET_MS);
      const yStart = Date.UTC(ist.getUTCFullYear(), 0, 1) - IST_OFFSET_MS;
      return { start: new Date(yStart), end: new Date(todayStart.getTime() + dayMs), label: 'year' };
    }
    case 'custom': {
      if (!from || !to) throw new BadRequestException('Provide from and to dates for custom range.');
      const start = istDayStart(new Date(from));
      const end = new Date(istDayStart(new Date(to)).getTime() + dayMs);
      if (isNaN(start.getTime()) || isNaN(end.getTime()) || start >= end) {
        throw new BadRequestException('Invalid custom date range.');
      }
      return { start, end, label: `${from}..${to}` };
    }
    case 'today':
    default:
      return { start: todayStart, end: new Date(todayStart.getTime() + dayMs), label: 'today' };
  }
}

function pdfEscape(text: string): string {
  return text.replace(/[^\x20-\x7e]/g, ' ').replace(/[()\\]/g, '\\$&');
}

function buildSimplePdf(title: string, headers: string[], rows: (string | number)[][]): Buffer {
  const lines = [
    title,
    `Generated: ${new Date().toISOString()}`,
    '',
    headers.join(' | '),
    '-'.repeat(Math.min(100, headers.join(' | ').length + 8)),
    ...rows.slice(0, 45).map((r) => r.map((c) => String(c ?? '')).join(' | ')),
  ];
  const ops = [
    'BT',
    '/F1 10 Tf',
    '40 760 Td',
    '14 TL',
    ...lines.map((l, i) => (i === 0 ? `(${pdfEscape(l)}) Tj` : `T* (${pdfEscape(l)}) Tj`)),
    'ET',
  ].join('\n');
  const objects = [
    '1 0 obj << /Type /Catalog /Pages 2 0 R >> endobj',
    '2 0 obj << /Type /Pages /Kids [3 0 R] /Count 1 >> endobj',
    '3 0 obj << /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >> endobj',
    `4 0 obj << /Length ${Buffer.byteLength(ops)} >> stream\n${ops}\nendstream endobj`,
    '5 0 obj << /Type /Font /Subtype /Type1 /BaseFont /Helvetica >> endobj',
  ];
  let out = '%PDF-1.4\n';
  const offsets: number[] = [];
  for (const obj of objects) {
    offsets.push(Buffer.byteLength(out));
    out += obj + '\n';
  }
  const xrefPos = Buffer.byteLength(out);
  out += `xref\n0 ${objects.length + 1}\n0000000000 65535 f \n`;
  for (const off of offsets) {
    out += String(off).padStart(10, '0') + ' 00000 n \n';
  }
  out += `trailer << /Size ${objects.length + 1} /Root 1 0 R >>\nstartxref\n${xrefPos}\n%%EOF`;
  return Buffer.from(out, 'utf8');
}

function buildCsv(headers: string[], rows: (string | number)[][]): string {
  const esc = (v: unknown) => {
    const s = String(v ?? '');
    return /[",\n\r]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s;
  };
  return '\uFEFF' + [headers.map(esc).join(','), ...rows.map((r) => r.map(esc).join(','))].join('\r\n');
}

class RangeQuery {
  @Optional() @IsIn(['today', 'yesterday', 'week', 'last_7_days', 'month', 'last_month', 'year', 'custom']) period?: string;
  @IsOptional() @IsString() from?: string;
  @IsOptional() @IsString() to?: string;
  @Optional() @IsIn(['csv', 'pdf']) format?: 'csv' | 'pdf';
}

class PrefsInput {
  @Optional() @IsBoolean() lowStock?: boolean;
  @Optional() @IsBoolean() outOfStock?: boolean;
  @Optional() @IsBoolean() customerReminders?: boolean;
  @Optional() @IsBoolean() supplierReminders?: boolean;
  @Optional() @IsBoolean() syncFailures?: boolean;
  @Optional() @IsBoolean() dailySummary?: boolean;
}

class SyncLogInput {
  @IsUUID('4') invoiceId!: string;
  @IsIn(['SYNCED', 'DUPLICATE', 'CONFLICT', 'ERROR']) status!: string;
  @IsOptional() @IsString() @Length(1, 250) message?: string;
  @IsOptional() @IsString() @Length(1, 80) device?: string;
}

@Controller('reports')
export class ReportsController {
  constructor(private readonly db: Database) {}

  @Get('outstanding-dashboard')
  async outstandingDashboard() {
    const now = new Date();
    const openInvoices = await this.db.invoice.findMany({
      where: { status: 'POSTED', duePaise: { gt: 0 } },
      include: { customer: { select: { id: true, name: true, code: true, phone: true } } },
      orderBy: { createdAt: 'asc' },
    });
    let totalOverduePaise = 0;
    let unpaidInvoicesCount = 0;
    let partialInvoicesCount = 0;
    const ageing = { d0_30: 0, d31_60: 0, d61_90: 0, d90_plus: 0 };

    for (const inv of openInvoices) {
      const paid = inv.totalPaise - inv.duePaise;
      if (paid === 0) unpaidInvoicesCount += 1;
      else partialInvoicesCount += 1;
      if (inv.dueDate && inv.dueDate < now) totalOverduePaise += inv.duePaise;
      const ageDays = Math.floor((now.getTime() - inv.createdAt.getTime()) / 86400000);
      if (ageDays <= 30) ageing.d0_30 += inv.duePaise;
      else if (ageDays <= 60) ageing.d31_60 += inv.duePaise;
      else if (ageDays <= 90) ageing.d61_90 += inv.duePaise;
      else ageing.d90_plus += inv.duePaise;
    }

    const customers = await this.db.$queryRaw<
      { id: string; name: string; code: string; phone: string | null; outstandingPaise: string; lastPaymentAt: Date | null }[]
    >`
      SELECT c.id, c.name, c.code, c.phone,
        COALESCE(SUM(l."debitPaise" - l."creditPaise"), 0)::text AS "outstandingPaise",
        MAX(CASE WHEN l."entryType" = 'PAYMENT' THEN l."createdAt" END) AS "lastPaymentAt"
      FROM customers c
      LEFT JOIN ledger_entries l ON c.id = l."customerId"
      GROUP BY c.id
      HAVING COALESCE(SUM(l."debitPaise" - l."creditPaise"), 0) > 0
      ORDER BY COALESCE(SUM(l."debitPaise" - l."creditPaise"), 0) DESC`;

    const totalOutstandingPaise = customers.reduce((s, c) => s + Number(c.outstandingPaise), 0);

    return {
      totalOutstandingPaise: String(totalOutstandingPaise),
      totalOverduePaise,
      unpaidInvoicesCount,
      partialInvoicesCount,
      ageing,
      customers,
      oldestInvoices: openInvoices.slice(0, 10),
    };
  }

  @Get('dashboard')
  async dashboard(@Current() actor: Actor, @Query() q: RangeQuery) {
    const { start, end, label } = dateRange(q.period, q.from, q.to);
    const privileged = actor.role === 'OWNER' || actor.role === 'ADMIN';

    const invoices = await this.db.invoice.findMany({
      where: { status: 'POSTED', createdAt: { gte: start, lt: end } },
      select: { totalPaise: true, duePaise: true, costs: true, details: true, createdAt: true, customerId: true },
    });
    const salesPaise = invoices.reduce((s, i) => s + i.totalPaise, 0);
    const averageInvoicePaise = invoices.length > 0 ? Math.round(salesPaise / invoices.length) : 0;
    const paidInvoicesCount = invoices.filter((i) => i.duePaise === 0).length;
    const partialInvoicesCount = invoices.filter((i) => i.duePaise > 0 && i.duePaise < i.totalPaise).length;
    const unpaidInvoicesCount = invoices.filter((i) => i.duePaise === i.totalPaise).length;
    const cogsPaise = invoices.reduce((s, inv) => {
      const costs = (inv.costs as { purchasePaise: number; units: number }[]) ?? [];
      return s + costs.reduce((cs, c) => cs + priceForUnits(c.purchasePaise ?? 0, c.units ?? 0), 0);
    }, 0);

    const paymentsAgg = await this.db.receipt.aggregate({
      where: { createdAt: { gte: start, lt: end } },
      _sum: { amountPaise: true },
    });
    const paymentsCollectedPaise = paymentsAgg._sum.amountPaise ?? 0;

    // Trend series grouped by IST day
    const trendMap = new Map<string, number>();
    const prodMap = new Map<string, { name: string; qty: number; revenuePaise: number }>();
    const custMap = new Map<string, { name: string; revenuePaise: number }>();
    for (const inv of invoices) {
      const istDay = new Date(inv.createdAt.getTime() + IST_OFFSET_MS).toISOString().slice(0, 10);
      trendMap.set(istDay, (trendMap.get(istDay) ?? 0) + inv.totalPaise);
      const det = inv.details as any;
      const cName = det?.customer?.name ?? 'Walk-in';
      const prevC = custMap.get(inv.customerId ?? 'walk-in') ?? { name: cName, revenuePaise: 0 };
      prevC.revenuePaise += inv.totalPaise;
      custMap.set(inv.customerId ?? 'walk-in', prevC);
      for (const l of (det?.lines as any[]) ?? []) {
        const prevP = prodMap.get(l.productId) ?? { name: l.name, qty: 0, revenuePaise: 0 };
        prevP.qty = new Prisma.Decimal(l.factor).times(l.quantity).plus(prevP.qty).toNumber();
        prevP.revenuePaise += l.totalPaise;
        prodMap.set(l.productId, prevP);
      }
    }

    const expByCat = await this.db.expense.groupBy({
      by: ['category'],
      where: { expenseDate: { gte: start, lt: end } },
      _sum: { amountPaise: true },
    });

    const outstandingInfo = await this.outstandingDashboard();

    const returnsAgg = await this.db.salesReturn.aggregate({
      where: { createdAt: { gte: start, lt: end } },
      _sum: { totalPaise: true },
    });
    const salesReturnsPaise = returnsAgg._sum.totalPaise ?? 0;
    const netSalesPaise = salesPaise - salesReturnsPaise;
    const grossProfitPaise = netSalesPaise - cogsPaise;

    const expAgg = await this.db.expense.aggregate({
      where: { expenseDate: { gte: start, lt: end } },
      _sum: { amountPaise: true },
    });
    const expensesPaise = expAgg._sum.amountPaise ?? 0;
    const netProfitPaise = grossProfitPaise - expensesPaise;

    const purAgg = privileged
      ? await this.db.purchase.aggregate({
          where: { createdAt: { gte: start, lt: end } },
          _sum: { totalPaise: true },
        })
      : { _sum: { totalPaise: 0 } };
    const purchasesPaise = purAgg._sum.totalPaise ?? 0;

    const [stockRow] = await this.db.$queryRaw<
      { total: number; low: number; out: number; value: string }[]
    >`
      SELECT COUNT(*)::int AS total,
        (COUNT(*) FILTER (WHERE stock > 0 AND stock <= "minStock"))::int AS low,
        (COUNT(*) FILTER (WHERE stock = 0))::int AS out,
        ROUND(COALESCE(SUM(stock * "purchasePaise"), 0))::text AS value
      FROM products WHERE active`;

    const [custDue] = await this.db.$queryRaw<{ due: string }[]>`
      SELECT COALESCE(SUM("debitPaise" - "creditPaise"), 0)::text AS due
      FROM ledger_entries WHERE "partyType" = 'CUSTOMER'`;
    const [supDue] = privileged
      ? await this.db.$queryRaw<{ due: string }[]>`
          SELECT COALESCE(SUM("creditPaise" - "debitPaise"), 0)::text AS due
          FROM ledger_entries WHERE "partyType" = 'SUPPLIER'`
      : [{ due: '0' }];

    const recentInvoices = await this.db.invoice.findMany({
      take: 10,
      orderBy: { number: 'desc' },
      omit: { requestHash: true, costs: true },
      include: { customer: { select: { name: true, code: true } } },
    });
    const recentPayments = await this.db.receipt.findMany({
      take: 10,
      orderBy: { createdAt: 'desc' },
      include: { invoice: { select: { number: true } } },
    });

    return {
      period: label,
      start,
      end,
      salesPaise,
      salesReturnsPaise,
      netSalesPaise,
      paymentsCollectedPaise,
      invoicesCount: invoices.length,
      averageInvoicePaise,
      paidInvoicesCount,
      partialInvoicesCount,
      unpaidInvoicesCount,
      overdueAmountPaise: outstandingInfo.totalOverduePaise,
      ageing: outstandingInfo.ageing,
      salesTrend: [...trendMap.entries()].sort().map(([day, totalPaise]) => ({ day, totalPaise })),
      expenseByCategory: expByCat.map((e) => ({
        category: e.category,
        amountPaise: e._sum.amountPaise ?? 0,
      })),
      topProducts: [...prodMap.values()].sort((a, b) => b.revenuePaise - a.revenuePaise).slice(0, 5),
      topCustomers: [...custMap.values()].sort((a, b) => b.revenuePaise - a.revenuePaise).slice(0, 5),
      ...(privileged
        ? {
            purchasesPaise,
            cogsPaise,
            grossProfitPaise,
            expensesPaise,
            netProfitPaise,
            inventoryValuePaise: stockRow!.value,
            supplierOutstandingPaise: supDue!.due,
          }
        : {}),
      totalProducts: stockRow!.total,
      lowStockCount: stockRow!.low,
      outOfStockCount: stockRow!.out,
      customerOutstandingPaise: custDue!.due,
      recentInvoices,
      recentPayments,
      accountingNote:
        'Gross profit = Net sales (posted invoices minus sales returns) minus COGS from immutable invoice cost snapshots. Net profit = Gross profit minus recorded expenses in the selected range.',
    };
  }

  private async computeReport(actor: Actor, type: string, q: RangeQuery) {
    const privileged = actor.role === 'OWNER' || actor.role === 'ADMIN';
    const privilegedOnly = ['profit', 'purchases', 'expenses', 'users'];
    if (privilegedOnly.includes(type) && !privileged) {
      throw new ForbiddenException('Only owner or admin can view this report.');
    }
    const { start, end, label } = dateRange(q.period, q.from, q.to);

    if (['daily', 'weekly', 'monthly', 'yearly'].includes(type)) {
      const rows = await this.db.invoice.findMany({
        where: { status: 'POSTED', createdAt: { gte: start, lt: end } },
        select: { number: true, totalPaise: true, duePaise: true, createdAt: true, details: true },
        orderBy: { createdAt: 'desc' },
      });
      return {
        title: `${type.toUpperCase()} Sales Report (${label})`,
        headers: ['Invoice #', 'Customer', 'Total (INR)', 'Due (INR)', 'Date'],
        rows: rows.map((r) => [
          r.number,
          (r.details as any)?.customer?.name ?? 'Walk-in',
          (r.totalPaise / 100).toFixed(2),
          (r.duePaise / 100).toFixed(2),
          r.createdAt.toISOString(),
        ]),
      };
    }

    if (type === 'products') {
      const invoices = await this.db.invoice.findMany({
        where: { status: 'POSTED', createdAt: { gte: start, lt: end } },
        select: { details: true },
      });
      const map = new Map<string, { name: string; sku: string; qty: number; amount: number }>();
      for (const inv of invoices) {
        for (const l of ((inv.details as any)?.lines ?? []) as any[]) {
          const prev = map.get(l.productId) ?? { name: l.name, sku: l.sku, qty: 0, amount: 0 };
          prev.qty = new Prisma.Decimal(l.factor).times(l.quantity).plus(prev.qty).toNumber();
          prev.amount += l.totalPaise;
          map.set(l.productId, prev);
        }
      }
      return {
        title: `Product-wise Sales (${label})`,
        headers: ['Product', 'SKU', 'Base Units Sold', 'Sales (INR)'],
        rows: [...map.values()]
          .sort((a, b) => b.amount - a.amount)
          .map((p) => [p.name, p.sku, p.qty, (p.amount / 100).toFixed(2)]),
      };
    }

    if (type === 'customers') {
      const invoices = await this.db.invoice.findMany({
        where: { status: 'POSTED', createdAt: { gte: start, lt: end } },
        include: { customer: { select: { name: true, code: true } } },
      });
      const map = new Map<string, { name: string; bills: number; total: number; due: number }>();
      for (const inv of invoices) {
        const key = inv.customerId ?? 'walk-in';
        const prev = map.get(key) ?? {
          name: inv.customer?.name ?? 'Walk-in',
          bills: 0,
          total: 0,
          due: 0,
        };
        prev.bills += 1;
        prev.total += inv.totalPaise;
        prev.due += inv.duePaise;
        map.set(key, prev);
      }
      return {
        title: `Customer-wise Sales (${label})`,
        headers: ['Customer', 'Bills', 'Sales (INR)', 'Due (INR)'],
        rows: [...map.values()]
          .sort((a, b) => b.total - a.total)
          .map((c) => [c.name, c.bills, (c.total / 100).toFixed(2), (c.due / 100).toFixed(2)]),
      };
    }

    if (type === 'purchases') {
      const list = await this.db.purchase.findMany({
        where: { createdAt: { gte: start, lt: end } },
        include: { supplier: { select: { name: true } } },
        orderBy: { createdAt: 'desc' },
      });
      return {
        title: `Purchase Report (${label})`,
        headers: ['Purchase #', 'Supplier', 'Ref', 'Total (INR)', 'Due (INR)', 'Date'],
        rows: list.map((p) => [
          p.number,
          p.supplier.name,
          p.supplierInvoice ?? '-',
          (p.totalPaise / 100).toFixed(2),
          (p.duePaise / 100).toFixed(2),
          p.createdAt.toISOString(),
        ]),
      };
    }

    if (type === 'expenses') {
      const list = await this.db.expense.findMany({
        where: { expenseDate: { gte: start, lt: end } },
        orderBy: { expenseDate: 'desc' },
      });
      return {
        title: `Expense Report (${label})`,
        headers: ['Category', 'Description', 'Method', 'Amount (INR)', 'Date'],
        rows: list.map((e) => [
          e.category,
          e.description,
          e.method,
          (e.amountPaise / 100).toFixed(2),
          e.expenseDate.toISOString(),
        ]),
      };
    }

    if (type === 'profit') {
      const dash = (await this.dashboard(actor, q)) as any;
      return {
        title: `Profit Report (${label})`,
        headers: ['Metric', 'Amount (INR)'],
        rows: [
          ['Sales Revenue', (dash.salesPaise / 100).toFixed(2)],
          ['Sales Returns', (dash.salesReturnsPaise / 100).toFixed(2)],
          ['Net Sales', (dash.netSalesPaise / 100).toFixed(2)],
          ['COGS (Cost Snapshot)', (dash.cogsPaise / 100).toFixed(2)],
          ['Gross Profit', (dash.grossProfitPaise / 100).toFixed(2)],
          ['Expenses', (dash.expensesPaise / 100).toFixed(2)],
          ['Net Profit', (dash.netProfitPaise / 100).toFixed(2)],
        ],
      };
    }

    if (type === 'stock') {
      const products = await this.db.product.findMany({
        where: { active: true },
        orderBy: { name: 'asc' },
      });
      return {
        title: 'Stock Report',
        headers: ['Product', 'SKU', 'Stock', 'Min Stock', 'Unit', 'Status'],
        rows: products.map((p) => [
          p.name,
          p.sku,
          p.stock.toNumber(),
          p.minStock.toNumber(),
          p.baseUnit,
          p.stock.isZero() ? 'OUT' : p.stock.lte(p.minStock) ? 'LOW' : 'OK',
        ]),
      };
    }

    if (type === 'movements') {
      const list = await this.db.stockMovement.findMany({
        where: { createdAt: { gte: start, lt: end } },
        include: { product: { select: { name: true, baseUnit: true } }, user: { select: { username: true } } },
        orderBy: { createdAt: 'desc' },
        take: 200,
      });
      return {
        title: `Stock Movements (${label})`,
        headers: ['Product', 'Delta', 'Unit', 'Reason', 'User', 'Date'],
        rows: list.map((m) => [
          m.product.name,
          m.delta.toNumber(),
          m.product.baseUnit,
          m.reason,
          m.user.username,
          m.createdAt.toISOString(),
        ]),
      };
    }

    if (type === 'payments') {
      const receipts = await this.db.receipt.findMany({
        where: { createdAt: { gte: start, lt: end } },
        include: { invoice: { select: { number: true } } },
        orderBy: { createdAt: 'desc' },
      });
      return {
        title: `Payment Receipts (${label})`,
        headers: ['Invoice #', 'Method', 'Amount (INR)', 'Date'],
        rows: receipts.map((r) => [
          r.invoice.number,
          r.method,
          (r.amountPaise / 100).toFixed(2),
          r.createdAt.toISOString(),
        ]),
      };
    }

    if (type === 'outstanding') {
      const customers = await this.db.$queryRaw<
        { name: string; code: string; phone: string | null; due: string }[]
      >`
        SELECT c.name, c.code, c.phone, COALESCE(SUM(l."debitPaise" - l."creditPaise"), 0)::text AS due
        FROM customers c LEFT JOIN ledger_entries l ON c.id = l."customerId"
        GROUP BY c.id HAVING COALESCE(SUM(l."debitPaise" - l."creditPaise"), 0) > 0
        ORDER BY COALESCE(SUM(l."debitPaise" - l."creditPaise"), 0) DESC`;
      return {
        title: 'Customer Outstanding Report',
        headers: ['Customer', 'Code', 'Phone', 'Due (INR)'],
        rows: customers.map((c) => [c.name, c.code, c.phone ?? '-', (Number(c.due) / 100).toFixed(2)]),
      };
    }

    if (type === 'users') {
      const rows = await this.db.$queryRaw<
        { username: string; displayName: string; bills: number; total: string }[]
      >`
        SELECT u.username, u."displayName", COUNT(i.id)::int AS bills, COALESCE(SUM(i."totalPaise"), 0)::text AS total
        FROM users u LEFT JOIN invoices i ON u.id = i."userId" AND i.status = 'POSTED'
          AND i."createdAt" >= ${start} AND i."createdAt" < ${end}
        GROUP BY u.id ORDER BY COALESCE(SUM(i."totalPaise"), 0) DESC`;
      return {
        title: `User-wise Billing (${label})`,
        headers: ['Username', 'Name', 'Bills', 'Sales (INR)'],
        rows: rows.map((u) => [u.username, u.displayName, u.bills, (Number(u.total) / 100).toFixed(2)]),
      };
    }

    throw new BadRequestException('Unknown report type.');
  }

  @Get(':type')
  report(@Current() actor: Actor, @Param('type') type: string, @Query() q: RangeQuery) {
    return this.computeReport(actor, type, q);
  }

  @Get(':type/export')
  async export(
    @Current() actor: Actor,
    @Param('type') type: string,
    @Query() q: RangeQuery,
    @Res() res: Response,
  ) {
    const data = await this.computeReport(actor, type, q);
    const format = q.format ?? 'csv';
    if (format === 'pdf') {
      const buf = buildSimplePdf(data.title, data.headers, data.rows);
      res.setHeader('Content-Type', 'application/pdf');
      res.setHeader('Content-Disposition', `attachment; filename="${type}-report.pdf"`);
      return res.send(buf);
    }
    const csv = buildCsv(data.headers, data.rows);
    res.setHeader('Content-Type', 'text/csv; charset=utf-8');
    res.setHeader('Content-Disposition', `attachment; filename="${type}-report.csv"`);
    return res.send(csv);
  }
}

@Controller('notifications')
export class NotificationsController {
  constructor(private readonly db: Database) {}

  @Get('preferences')
  async prefs(@Current() actor: Actor) {
    const existing = await this.db.notificationPreference.findUnique({
      where: { userId: actor.userId },
    });
    return (
      existing ?? {
        userId: actor.userId,
        lowStock: true,
        outOfStock: true,
        customerReminders: true,
        supplierReminders: true,
        syncFailures: true,
        dailySummary: true,
      }
    );
  }

  @Patch('preferences')
  updatePrefs(@Current() actor: Actor, @Body() input: PrefsInput) {
    return this.db.notificationPreference.upsert({
      where: { userId: actor.userId },
      create: { userId: actor.userId, ...input },
      update: input,
    });
  }

  @Get()
  async list(@Current() actor: Actor) {
    const prefs = await this.prefs(actor);
    const alerts: { type: string; severity: string; title: string; body: string }[] = [];
    const privileged = actor.role === 'OWNER' || actor.role === 'ADMIN';

    if (prefs.outOfStock) {
      const out = await this.db.product.findMany({
        where: { active: true, stock: 0 },
        select: { name: true, sku: true },
        take: 10,
      });
      for (const p of out) {
        alerts.push({
          type: 'OUT_OF_STOCK',
          severity: 'high',
          title: `Out of stock: ${p.name}`,
          body: `SKU ${p.sku} has 0 stock remaining.`,
        });
      }
    }

    if (prefs.lowStock) {
      const low = await this.db.product.findMany({
        where: { active: true, stock: { gt: 0, lte: this.db.product.fields.minStock } },
        select: { name: true, stock: true, minStock: true, baseUnit: true },
        take: 10,
      });
      for (const p of low) {
        alerts.push({
          type: 'LOW_STOCK',
          severity: 'medium',
          title: `Low stock: ${p.name}`,
          body: `${p.stock} ${p.baseUnit} left (min ${p.minStock}).`,
        });
      }
    }

    if (prefs.customerReminders && actor.role !== 'VIEWER') {
      const due = await this.db.$queryRaw<{ name: string; due: string }[]>`
        SELECT c.name, COALESCE(SUM(l."debitPaise" - l."creditPaise"), 0)::text AS due
        FROM customers c LEFT JOIN ledger_entries l ON c.id = l."customerId"
        GROUP BY c.id HAVING COALESCE(SUM(l."debitPaise" - l."creditPaise"), 0) > 0
        ORDER BY COALESCE(SUM(l."debitPaise" - l."creditPaise"), 0) DESC LIMIT 5`;
      for (const c of due) {
        alerts.push({
          type: 'CUSTOMER_DUE',
          severity: 'medium',
          title: `Payment reminder: ${c.name}`,
          body: `Outstanding balance ₹${(Number(c.due) / 100).toFixed(2)}.`,
        });
      }
    }

    if (prefs.supplierReminders && privileged) {
      const due = await this.db.$queryRaw<{ name: string; due: string }[]>`
        SELECT s.name, COALESCE(SUM(l."creditPaise" - l."debitPaise"), 0)::text AS due
        FROM suppliers s LEFT JOIN ledger_entries l ON s.id = l."supplierId"
        GROUP BY s.id HAVING COALESCE(SUM(l."creditPaise" - l."debitPaise"), 0) > 0
        ORDER BY COALESCE(SUM(l."creditPaise" - l."debitPaise"), 0) DESC LIMIT 5`;
      for (const s of due) {
        alerts.push({
          type: 'SUPPLIER_DUE',
          severity: 'medium',
          title: `Supplier due: ${s.name}`,
          body: `Payable balance ₹${(Number(s.due) / 100).toFixed(2)}.`,
        });
      }
    }

    if (prefs.syncFailures) {
      const failed = await this.db.syncLog.findMany({
        where: { userId: actor.userId, status: { in: ['CONFLICT', 'ERROR'] } },
        orderBy: { createdAt: 'desc' },
        take: 5,
      });
      for (const f of failed) {
        alerts.push({
          type: 'SYNC_FAILED',
          severity: 'high',
          title: `Sync ${f.status.toLowerCase()}`,
          body: f.message ?? `Invoice ${f.invoiceId} needs review.`,
        });
      }
    }

    if (prefs.dailySummary) {
      const { start, end } = dateRange('today');
      const agg = await this.db.invoice.aggregate({
        where: { status: 'POSTED', createdAt: { gte: start, lt: end } },
        _sum: { totalPaise: true },
        _count: { _all: true },
      });
      alerts.push({
        type: 'DAILY_SUMMARY',
        severity: 'info',
        title: "Today's sales summary",
        body: `${agg._count._all} bills totaling ₹${((agg._sum.totalPaise ?? 0) / 100).toFixed(2)}.`,
      });
    }

    return alerts;
  }
}

@Controller('sync')
export class SyncController {
  constructor(private readonly db: Database) {}

  @Roles('OWNER', 'ADMIN', 'BILLING')
  @Post('log')
  async log(@Current() actor: Actor, @Body() input: SyncLogInput) {
    const session = await this.db.session.findUnique({
      where: { id: actor.sessionId },
      select: { device: true },
    });
    return this.db.syncLog.create({
      data: {
        id: randomUUID(),
        userId: actor.userId,
        sessionId: actor.sessionId,
        device: input.device ?? session?.device ?? 'Mobile',
        invoiceId: input.invoiceId,
        status: input.status,
        message: input.message,
      },
    });
  }

  @Get('history')
  @Header('Cache-Control', 'no-store')
  history(@Current() actor: Actor) {
    const privileged = actor.role === 'OWNER' || actor.role === 'ADMIN';
    return this.db.syncLog.findMany({
      where: privileged ? undefined : { userId: actor.userId },
      orderBy: { createdAt: 'desc' },
      take: 100,
    });
  }
}
