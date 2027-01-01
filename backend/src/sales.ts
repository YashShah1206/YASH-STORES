import {
  BadRequestException,
  Body,
  ConflictException,
  Controller,
  Get,
  HttpCode,
  Param,
  ParseUUIDPipe,
  Patch,
  Post,
  Query,
  Res,
} from '@nestjs/common';
import { Type } from 'class-transformer';
import {
  ArrayMaxSize,
  ArrayMinSize,
  IsArray,
  IsBoolean,
  IsDateString,
  IsIn,
  IsOptional,
  IsUUID,
  Matches,
  ValidateNested,
} from 'class-validator';
import type { Response } from 'express';
import { createHash, randomUUID } from 'node:crypto';
import { Actor, audit, Database } from './db.js';
import { Prisma } from './generated/prisma/client.js';
import { Current, Roles } from './access.js';
import { Optional, Text, Whole } from './validation.js';
import { key, priceSelection, Quantity } from './options.js';
import { recordLedger } from './operations.js';
import { packUnits } from './stock.js';

class CustomerInput {
  @Text(120) name!: string;
  @Text(80) code!: string;
  @IsOptional() @Text(80) ownerName?: string;
  @IsOptional() @Text(20) @Matches(/^[+0-9 -]{6,20}$/) phone?: string;
  @IsOptional() @Text(15, 15) @Matches(/^[A-Z0-9]{15}$/) gstin?: string;
  @IsOptional() @Text(250) address?: string;
  @Optional() @Whole() creditLimitPaise = 0;
  @Optional() @Whole() openingBalancePaise = 0;
}
class EditCustomer {
  @Whole(1) version!: number;
  @Optional() @Text(120) name?: string;
  @IsOptional() @Text(80) ownerName?: string | null;
  @IsOptional() @Text(20) @Matches(/^[+0-9 -]{6,20}$/) phone?: string | null;
  @IsOptional() @Text(15, 15) @Matches(/^[A-Z0-9]{15}$/) gstin?: string | null;
  @IsOptional() @Text(250) address?: string | null;
  @Optional() @Whole() creditLimitPaise?: number;
}
class CustomerPaymentInput {
  @IsUUID('4') id!: string;
  @Whole(1) amountPaise!: number;
  @IsIn(['CASH', 'UPI', 'BANK']) method!: string;
  @IsOptional() @Text(200) notes?: string;
}
class CancelInvoiceInput {
  @Text(250) reason!: string;
}
class SaleReturnLine {
  @IsUUID('4') productId!: string;
  @Text(24) unit!: string;
  @Whole(1) quantity!: number;
}
class SaleReturnInput {
  @IsUUID('4') id!: string;
  @Text(250) reason!: string;
  @IsArray()
  @ArrayMinSize(1)
  @ArrayMaxSize(100)
  @ValidateNested({ each: true })
  @Type(() => SaleReturnLine)
  lines!: SaleReturnLine[];
}
class Selection {
  @IsUUID('4') productId!: string;
  @Whole(1) version!: number;
  @IsArray()
  @ArrayMinSize(1)
  @ArrayMaxSize(21)
  @ValidateNested({ each: true })
  @Type(() => Quantity)
  lines!: Quantity[];
}
class Cart {
  @IsArray()
  @ArrayMinSize(1)
  @ArrayMaxSize(100)
  @ValidateNested({ each: true })
  @Type(() => Selection)
  items!: Selection[];
  @Optional() @IsIn(['WHOLESALE', 'SELLING']) mode: 'WHOLESALE' | 'SELLING' = 'WHOLESALE';
  @Optional() @Whole() discountPaise = 0;
  @IsOptional() @IsUUID('4') customerId?: string;
  @Optional() @IsIn(['NORMAL', 'LOCAL', 'INTERSTATE']) tax = 'NORMAL';
  @Optional() @Text(15, 15) @Matches(/^[A-Z0-9]{15}$/) sellerGstin?: string;
  @Optional() @Text(250) sellerAddress?: string;
}
const methods = ['CASH', 'UPI', 'BANK'];
class Checkout extends Cart {
  @IsUUID('4') id!: string;
  @Whole(1) expectedPaise!: number;
  @IsIn([...methods, 'CREDIT']) method!: string;
  @Whole() paidPaise!: number;
  @Optional() @IsDateString() dueDate?: string;
  @Optional() @IsBoolean() overrideCreditLimit?: boolean;
}
class Collection {
  @IsUUID('4') id!: string;
  @Whole(1) amountPaise!: number;
  @IsIn(methods) method!: string;
  @IsOptional() @Text(80) reference?: string;
  @IsOptional() @Text(200) notes?: string;
}
class BusinessSettingsInput {
  @Optional() @Text(120) shopName?: string;
  @IsOptional() @Text(250) address?: string | null;
  @IsOptional() @Text(20) phone?: string | null;
  @IsOptional() @Text(120) email?: string | null;
  @IsOptional() @Text(120) website?: string | null;
  @IsOptional() @Text(15, 15) @Matches(/^[A-Z0-9]{15}$/) gstin?: string | null;
  @Optional() @Whole(0) defaultTermsDays?: number;
  @Optional() @IsIn(['CLASSIC', 'MODERN', 'MINIMAL']) invoiceTemplate?: string;
}
class InvoiceFilter {
  @Optional() @IsIn(['today']) period?: string;
  @Optional() @IsUUID('4') customerId?: string;
  @Optional() @IsIn(['yes', 'no']) outstanding?: string;
  @Optional() @Text(80, 0) q?: string;
}
type Tx = Prisma.TransactionClient;
const invoiceRead = {
  include: {
    payments: { orderBy: { createdAt: 'asc' } },
    returns: { orderBy: { createdAt: 'asc' } },
  },
  omit: { requestHash: true, costs: true },
} as const;
const fail = (message: string): never => {
  throw new BadRequestException(message);
};
const amount = (v: number) =>
  Number.isSafeInteger(v) && v >= 0 && v <= 2147483647 ? v : fail('Amount outside the supported range.');
const rounded = (a: number, b: number, c: number) =>
  Number((BigInt(a) * BigInt(b) + BigInt(Math.floor(c / 2))) / BigInt(c));

async function calculate(tx: Tx, input: Cart, actor: Actor) {
  const gst = input.tax !== 'NORMAL';
  if (gst && (!input.sellerGstin || !input.sellerAddress))
    fail('Enter the verified shop GSTIN and address.');
  const customer = input.customerId
    ? await tx.customer.findUniqueOrThrow({ where: { id: input.customerId } })
    : null;
  const ids = input.items.map((i) => i.productId);
  if (new Set(ids).size !== ids.length || ids.some((id) => !id))
    fail('Combine all pack sizes of each product.');
  const products = await tx.product.findMany({
    where: { id: { in: ids } },
    include: { packs: true, rates: true },
  });
  const raw = input.items.flatMap((selection) => {
    const p = products.find((p) => p.id === selection.productId);
    if (!p || p.version !== selection.version || !p.active)
      throw new ConflictException('Product changed. Remove it and add again.');
    if (gst && (!p.hsn || p.gstBps === null))
      fail('Set a verified HSN and tax rate for ' + p.name + '.');
    const quote = priceSelection(
      p,
      { ...input, lines: selection.lines, retailer: customer?.code ?? '' },
      actor,
    );
    if (quote.remaining < 0)
      throw new ConflictException(
        'Insufficient stock for ' + p.name + '. Available ' + p.stock + ' ' + p.baseUnit + '.',
      );
    return quote.lines.map((l) => ({
      ...l,
      productId: p.id,
      name: p.name,
      sku: p.sku,
      baseUnit: p.baseUnit,
      hsn: gst ? p.hsn : null,
      bps: gst ? p.gstBps! : 0,
      inclusive: gst && p.inclusive,
    }));
  });
  const subtotalPaise = amount(raw.reduce((sum, l) => sum + l.amountPaise, 0));
  if (input.discountPaise >= subtotalPaise) fail('Discount must be smaller than the subtotal.');
  let allocated = 0,
    seen = 0;
  const lines = raw.map((l) => {
    seen += l.amountPaise;
    const next = rounded(seen, input.discountPaise, subtotalPaise);
    const discountPaise = next - allocated;
    allocated = next;
    const net = l.amountPaise - discountPaise;
    const taxPaise = rounded(net, l.bps, l.inclusive ? 10000 + l.bps : 10000);
    const taxablePaise = l.inclusive ? net - taxPaise : net;
    const cgstPaise = input.tax === 'LOCAL' ? Math.floor(taxPaise / 2) : 0;
    const sgstPaise = input.tax === 'LOCAL' ? taxPaise - cgstPaise : 0;
    const igstPaise = input.tax === 'INTERSTATE' ? taxPaise : 0;
    return {
      ...l,
      discountPaise,
      taxablePaise,
      taxPaise,
      cgstPaise,
      sgstPaise,
      igstPaise,
      totalPaise: taxablePaise + taxPaise,
    };
  });
  const sum = (
    k: 'taxablePaise' | 'cgstPaise' | 'sgstPaise' | 'igstPaise' | 'taxPaise' | 'totalPaise',
  ) => amount(lines.reduce((s, l) => s + l[k], 0));
  const user = await tx.user.findUniqueOrThrow({
    where: { id: actor.userId },
    select: { displayName: true },
  });
  const summary = {
    mode: input.mode,
    tax: input.tax,
    sellerGstin: gst ? input.sellerGstin! : null,
    sellerAddress: gst ? input.sellerAddress! : null,
    cashier: user.displayName,
    customer: customer
      ? {
          name: customer.name,
          code: customer.code,
          phone: customer.phone,
          gstin: customer.gstin,
          address: customer.address,
        }
      : null,
    subtotalPaise,
    discountPaise: input.discountPaise,
    lines,
    taxablePaise: sum('taxablePaise'),
    cgstPaise: sum('cgstPaise'),
    sgstPaise: sum('sgstPaise'),
    igstPaise: sum('igstPaise'),
    taxPaise: sum('taxPaise'),
    totalPaise: sum('totalPaise'),
  };
  const costs = products.map((p) => ({
    productId: p.id,
    version: p.version,
    purchasePaise: p.purchasePaise,
    units: lines.filter((l) => l.productId === p.id)
      .reduce((s, l) => packUnits(l.factor, l.quantity, s), 0),
  }));
  return { summary, costs };
}

function pdfText(text: string): string {
  return text.replace(/[^\x20-\x7e]/g, ' ').replace(/[()\\]/g, '\\$&');
}

function renderSimplePdf(title: string, lines: string[]): Buffer {
  const all = [title, ...lines];
  const ops = [
    'BT',
    '/F1 9 Tf',
    '40 760 Td',
    '13 TL',
    ...all.slice(0, 52).map((l, i) => (i === 0 ? `(${pdfText(l)}) Tj` : `T* (${pdfText(l)}) Tj`)),
    'ET',
  ].join('\n');
  const objects = [
    '1 0 obj << /Type /Catalog /Pages 2 0 R >> endobj',
    '2 0 obj << /Type /Pages /Kids [3 0 R] /Count 1 >> endobj',
    '3 0 obj << /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >> endobj',
    `4 0 obj << /Length ${Buffer.byteLength(ops)} >> stream\n${ops}\nendstream endobj`,
    '5 0 obj << /Type /Font /Subtype /Type1 /BaseFont /Courier >> endobj',
  ];
  let out = '%PDF-1.4\n';
  const offsets: number[] = [];
  for (const obj of objects) {
    offsets.push(Buffer.byteLength(out));
    out += obj + '\n';
  }
  const xref = Buffer.byteLength(out);
  out += `xref\n0 ${objects.length + 1}\n0000000000 65535 f \n`;
  for (const off of offsets) out += String(off).padStart(10, '0') + ' 00000 n \n';
  out += `trailer << /Size ${objects.length + 1} /Root 1 0 R >>\nstartxref\n${xref}\n%%EOF`;
  return Buffer.from(out, 'utf8');
}

// A retry from a timed-out device must observe the original committed result.
async function lock(tx: Tx, id: string) {
  await tx.$queryRaw`SELECT 1 FROM pg_advisory_xact_lock(hashtextextended(${id}::text,0))`;
}

@Controller()
export class SalesController {
  constructor(private readonly db: Database) {}
  @Roles('OWNER', 'ADMIN', 'BILLING')
  @Post('customers')
  customer(@Current() actor: Actor, @Body() data: CustomerInput) {
    return this.db.$transaction(async (tx) => {
      const created = await tx.customer.create({ data: { ...data, code: key(data.code) } });
      if (data.openingBalancePaise > 0) {
        await recordLedger(tx, actor, {
          partyType: 'CUSTOMER',
          customerId: created.id,
          entryType: 'OPENING',
          referenceId: created.id,
          debitPaise: data.openingBalancePaise,
          note: 'Opening balance',
        });
      }
      await audit(tx, actor, 'CUSTOMER_CREATED', created.id);
      return created;
    });
  }

  @Roles('OWNER', 'ADMIN', 'BILLING')
  @Patch('customers/:id')
  editCustomer(
    @Current() actor: Actor,
    @Param('id', ParseUUIDPipe) id: string,
    @Body() data: EditCustomer,
  ) {
    const { version, ...rest } = data;
    return this.db.$transaction(async (tx) => {
      const changes = await tx.customer.updateMany({
        where: { id, version },
        data: { ...rest, version: { increment: 1 } },
      });
      if (!changes.count) throw new ConflictException('Customer changed. Reload and retry.');
      await audit(tx, actor, 'CUSTOMER_UPDATED', id);
      return tx.customer.findUniqueOrThrow({ where: { id } });
    });
  }

  @Get('customers')
  customers() {
    return this.db.$queryRaw`
      SELECT c.*,
        COALESCE(SUM(l."debitPaise" - l."creditPaise"), 0)::text AS "outstandingPaise"
      FROM customers c
      LEFT JOIN ledger_entries l ON c.id = l."customerId"
      GROUP BY c.id
      ORDER BY c.name, c.code`;
  }

  @Get('customers/:id/ledger')
  async customerLedger(@Param('id', ParseUUIDPipe) id: string) {
    const customer = await this.db.customer.findUniqueOrThrow({ where: { id } });
    const entries = await this.db.ledgerEntry.findMany({
      where: { customerId: id },
      orderBy: { createdAt: 'asc' },
    });
    const balancePaise = entries.reduce((sum, e) => sum + e.debitPaise - e.creditPaise, 0);
    return { customer, balancePaise: String(balancePaise), entries };
  }

  @Get('customers/:id/ledger/export')
  async exportCustomerLedger(
    @Param('id', ParseUUIDPipe) id: string,
    @Query('format') format: string = 'csv',
    @Res() res: Response,
  ) {
    const data = await this.customerLedger(id);
    let running = 0;
    const rows = data.entries.map((e) => {
      running += e.debitPaise - e.creditPaise;
      return [
        e.createdAt.toISOString(),
        e.note ?? e.entryType,
        e.debitPaise > 0 ? (e.debitPaise / 100).toFixed(2) : '-',
        e.creditPaise > 0 ? (e.creditPaise / 100).toFixed(2) : '-',
        (running / 100).toFixed(2),
      ];
    });
    if (format === 'pdf') {
      const pdf = renderSimplePdf(`Customer Ledger - ${data.customer.name}`, [
        `Code: ${data.customer.code} | Closing Balance: INR ${(Number(data.balancePaise) / 100).toFixed(2)}`,
        '-'.repeat(80),
        'Date | Transaction | Debit | Credit | Balance',
        ...rows.map((r) => r.join(' | ')),
      ]);
      res.setHeader('Content-Type', 'application/pdf');
      res.setHeader('Content-Disposition', `attachment; filename="ledger-${data.customer.code}.pdf"`);
      return res.send(pdf);
    }
    const esc = (v: unknown) => {
      const s = String(v ?? '');
      return /[",\n\r]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s;
    };
    const csv =
      '\uFEFF' +
      [
        ['Date', 'Transaction', 'Debit (INR)', 'Credit (INR)', 'Balance (INR)'].join(','),
        ...rows.map((r) => r.map(esc).join(',')),
      ].join('\r\n');
    res.setHeader('Content-Type', 'text/csv; charset=utf-8');
    res.setHeader('Content-Disposition', `attachment; filename="ledger-${data.customer.code}.csv"`);
    return res.send(csv);
  }

  @Get('settings/business')
  async getBusinessSettings() {
    const existing = await this.db.businessSettings.findUnique({ where: { id: 1 } });
    return (
      existing ?? {
        id: 1,
        shopName: 'Kamlesh Stores',
        address: null,
        phone: null,
        email: null,
        website: null,
        gstin: null,
        defaultTermsDays: 15,
        invoiceTemplate: 'CLASSIC',
      }
    );
  }

  @Roles('OWNER', 'ADMIN')
  @Patch('settings/business')
  async updateBusinessSettings(@Current() actor: Actor, @Body() input: BusinessSettingsInput) {
    return this.db.$transaction(async (tx) => {
      const updated = await tx.businessSettings.upsert({
        where: { id: 1 },
        create: { id: 1, ...input },
        update: input,
      });
      await audit(tx, actor, 'BUSINESS_SETTINGS_UPDATED', actor.userId);
      return updated;
    });
  }

  @Get('invoices/:id/pdf')
  async invoicePdf(@Param('id', ParseUUIDPipe) id: string, @Res() res: Response) {
    const inv = await this.db.invoice.findUniqueOrThrow({ where: { id }, ...invoiceRead });
    const biz = await this.getBusinessSettings();
    const d = inv.details as any;
    const paid = inv.totalPaise - inv.duePaise;
    const overdue = inv.status === 'POSTED' && inv.duePaise > 0 && inv.dueDate && inv.dueDate < new Date();
    const payStatus =
      inv.status === 'CANCELLED'
        ? 'CANCELLED'
        : overdue
          ? 'OVERDUE'
          : inv.duePaise === 0
            ? 'PAID'
            : paid > 0
              ? 'PARTIALLY PAID'
              : 'UNPAID / CREDIT';
    const padR = (s: string, w: number) => (s.length >= w ? s.slice(0, w) : s.padEnd(w));
    const padL = (s: string, w: number) => (s.length >= w ? s.slice(0, w) : s.padStart(w));
    const center = (s: string, w = 48) =>
      s.length >= w ? s : ' '.repeat(Math.floor((w - s.length) / 2)) + s;
    const itemLines = (d.lines as any[]) ?? [];
    const totalQty = itemLines.reduce((s, l) => s + (l.quantity ?? 0), 0);
    const sep = '-'.repeat(48);
    const dbl = '='.repeat(48);
    const lines = [
      center(d.tax === 'NORMAL' ? 'CASH MEMO / WHOLESALE BILL' : 'TAX INVOICE (GST)'),
      [biz.address, biz.phone, biz.email].filter(Boolean).length
        ? center([biz.address, biz.phone, biz.email].filter(Boolean).join(' | '))
        : '',
      biz.gstin ? center(`GSTIN: ${biz.gstin}`) : '',
      dbl,
      padR(`Bill No: #${inv.number}`, 26) + `Date: ${inv.createdAt.toISOString().slice(0, 10)}`,
      padR(`Cashier: ${d.cashier}`, 26) + (inv.dueDate ? `Due : ${inv.dueDate.toISOString().slice(0, 10)}` : ''),
      `Customer: ${d.customer?.name ?? 'Walk-in'}${d.customer?.phone ? ` (${d.customer.phone})` : ''}`,
      d.customer?.address ? `Address : ${d.customer.address}` : '',
      sep,
      padR('ITEM', 22) + padL('QTY', 6) + padL('RATE', 10) + padL('AMT', 10),
      sep,
      ...itemLines.flatMap((l) => [
        String(l.name),
        padR(`  ${l.unit}`, 22) +
          padL(String(l.quantity), 6) +
          padL((l.pricePaise / 100).toFixed(2), 10) +
          padL((l.amountPaise / 100).toFixed(2), 10),
      ]),
      sep,
      padR(`Total Items: ${itemLines.length}`, 24) + padL(`Total Qty: ${totalQty}`, 24),
      sep,
      padR('Subtotal', 30) + padL(`INR ${(d.subtotalPaise / 100).toFixed(2)}`, 18),
      d.discountPaise > 0
        ? padR('Discount / Savings', 30) + padL(`-INR ${(d.discountPaise / 100).toFixed(2)}`, 18)
        : '',
      d.tax !== 'NORMAL' ? padR('Tax', 30) + padL(`INR ${(d.taxPaise / 100).toFixed(2)}`, 18) : '',
      dbl,
      padR('NET PAYABLE / TOTAL', 26) + padL(`INR ${(inv.totalPaise / 100).toFixed(2)}`, 22),
      dbl,
      padR('Amount Received', 30) + padL(`INR ${(paid / 100).toFixed(2)}`, 18),
      padR('Remaining Outstanding', 30) + padL(`INR ${(inv.duePaise / 100).toFixed(2)}`, 18),
      center(`PAYMENT STATUS: ${payStatus}`),
      d.discountPaise > 0 ? center(`*** YOU SAVED INR ${(d.discountPaise / 100).toFixed(2)} ***`) : '',
      sep,
      center('*** THANK YOU! VISIT AGAIN ***'),
    ].filter(Boolean);
    const pdf = renderSimplePdf(center(biz.shopName.toUpperCase()), lines);
    res.setHeader('Content-Type', 'application/pdf');
    res.setHeader('Content-Disposition', `inline; filename="invoice-${inv.number}.pdf"`);
    return res.send(pdf);
  }

  @Roles('OWNER', 'ADMIN', 'BILLING')
  @Post('customers/:id/payments')
  collectCustomerPayment(
    @Current() actor: Actor,
    @Param('id', ParseUUIDPipe) customerId: string,
    @Body() input: CustomerPaymentInput,
  ) {
    return this.db.$transaction(async (tx) => {
      await lock(tx, input.id);
      const existing = await tx.ledgerEntry.findFirst({
        where: { customerId, referenceId: input.id, entryType: 'PAYMENT' },
      });
      if (existing) return existing;
      await tx.customer.findUniqueOrThrow({ where: { id: customerId } });
      let remaining = input.amountPaise;
      const openInvoices = await tx.invoice.findMany({
        where: { customerId, status: 'POSTED', duePaise: { gt: 0 } },
        orderBy: { createdAt: 'asc' },
      });
      for (const inv of openInvoices) {
        if (remaining <= 0) break;
        const allocate = Math.min(remaining, inv.duePaise);
        await tx.invoice.update({
          where: { id: inv.id },
          data: { duePaise: { decrement: allocate } },
        });
        await tx.receipt.create({
          data: {
            id: randomUUID(),
            invoiceId: inv.id,
            amountPaise: allocate,
            method: input.method,
            userId: actor.userId,
            sessionId: actor.sessionId,
          },
        });
        remaining -= allocate;
      }
      const entry = await recordLedger(tx, actor, {
        partyType: 'CUSTOMER',
        customerId,
        entryType: 'PAYMENT',
        referenceId: input.id,
        creditPaise: input.amountPaise,
        note: input.notes ?? `Payment (${input.method})`,
      });
      await audit(tx, actor, 'CUSTOMER_PAYMENT', input.id);
      return entry;
    });
  }

  @Get('invoices')
  async invoices(@Query() query: InvoiceFilter) {
    const since =
      query.period === 'today'
        ? (
            await this.db.$queryRaw<{ start: Date }[]>`
      SELECT date_trunc('day', now() AT TIME ZONE 'Asia/Kolkata') AT TIME ZONE 'Asia/Kolkata' AS start`
          )[0]!.start
        : undefined;
    const q = query.q?.trim();
    const num = q && /^\d+$/.test(q) ? Number(q) : undefined;
    return this.db.invoice.findMany({
      ...invoiceRead,
      where: {
        createdAt: since ? { gte: since } : undefined,
        customerId: query.customerId,
        duePaise: query.outstanding === 'yes' ? { gt: 0 } : undefined,
        OR: q
          ? [
              ...(num !== undefined ? [{ number: num }] : []),
              { customer: { name: { contains: q, mode: 'insensitive' } } },
              { customer: { code: { contains: q.toLowerCase() } } },
            ]
          : undefined,
      },
      take: 100,
      orderBy: { number: 'desc' },
    });
  }

  @Get('invoices/:id')
  invoice(@Param('id', ParseUUIDPipe) id: string) {
    return this.db.invoice.findUniqueOrThrow({ where: { id }, ...invoiceRead });
  }

  @Post('invoices/preview')
  @HttpCode(200)
  @Roles('OWNER', 'ADMIN', 'BILLING')
  preview(@Current() actor: Actor, @Body() input: Cart) {
    return this.db.$transaction(async (tx) => (await calculate(tx, input, actor)).summary, {
      isolationLevel: 'RepeatableRead',
    });
  }

  @Post('invoices')
  @Roles('OWNER', 'ADMIN', 'BILLING')
  save(@Current() actor: Actor, @Body() input: Checkout) {
    const id = input.id;
    const requestHash = createHash('sha256').update(JSON.stringify(input)).digest('hex');
    return this.db.$transaction(
      async (tx) => {
        await lock(tx, id);
        const existing = await tx.invoice.findUnique({
          where: { id },
          select: { userId: true, requestHash: true },
        });
        if (existing) {
          if (existing.userId !== actor.userId || existing.requestHash !== requestHash)
            throw new ConflictException('This transaction ID has already been used.');
          return tx.invoice.findUniqueOrThrow({ where: { id }, ...invoiceRead });
        }
        const { summary, costs } = await calculate(tx, input, actor);
        const totalPaise = summary.totalPaise;
        if (totalPaise !== input.expectedPaise)
          throw new ConflictException('Total changed. Review the invoice again.');
        const duePaise = totalPaise - input.paidPaise;
        if (duePaise < 0 || (input.method === 'CREDIT') !== (input.paidPaise === 0))
          fail('Check payment mode and amount.');
        if (duePaise > 0 && !input.customerId)
          fail('Select a customer for unpaid or partially paid bills.');
        if (duePaise > 0 && input.customerId) {
          const customer = await tx.customer.findUniqueOrThrow({ where: { id: input.customerId } });
          if (customer.creditLimitPaise > 0) {
            const agg = await tx.ledgerEntry.aggregate({
              where: { customerId: input.customerId },
              _sum: { debitPaise: true, creditPaise: true },
            });
            const currentDue = (agg._sum.debitPaise ?? 0) - (agg._sum.creditPaise ?? 0);
            if (currentDue + duePaise > customer.creditLimitPaise) {
              if (input.overrideCreditLimit && ['OWNER', 'ADMIN'].includes(actor.role)) {
                await audit(tx, actor, 'CREDIT_LIMIT_OVERRIDE', input.customerId);
              } else {
                fail('Credit limit exceeded for this customer.');
              }
            }
          }
        }
        const biz = await tx.businessSettings.findUnique({ where: { id: 1 } });
        const computedDueDate = input.dueDate
          ? new Date(input.dueDate)
          : duePaise > 0
            ? new Date(Date.now() + (biz?.defaultTermsDays ?? 15) * 86400000)
            : null;
        const who = { userId: actor.userId, sessionId: actor.sessionId };
        const created = await tx.invoice.create({
          data: {
            id,
            requestHash,
            ...who,
            customerId: input.customerId,
            totalPaise,
            duePaise,
            dueDate: computedDueDate,
            details: summary,
            costs,
          },
        });
        for (const cost of costs.sort((a, b) => a.productId.localeCompare(b.productId))) {
          const updated = await tx.product.updateMany({
            where: {
              id: cost.productId,
              active: true,
              version: cost.version,
              stock: { gte: cost.units },
            },
            data: { stock: { decrement: cost.units } },
          });
          if (updated.count !== 1)
            throw new ConflictException('Stock or prices changed on another device. Review the bill.');
          await tx.stockMovement.create({
            data: {
              ...who,
              productId: cost.productId,
              reason: 'SALE',
              reference: id,
              delta: -cost.units,
            },
          });
        }
        if (input.customerId) {
          await recordLedger(tx, actor, {
            partyType: 'CUSTOMER',
            customerId: input.customerId,
            entryType: 'INVOICE',
            referenceId: id,
            debitPaise: totalPaise,
            note: `Invoice #${created.number}`,
          });
        }
        if (input.paidPaise > 0) {
          await tx.receipt.create({
            data: {
              id: randomUUID(),
              ...who,
              invoiceId: id,
              method: input.method,
              amountPaise: input.paidPaise,
            },
          });
          if (input.customerId) {
            await recordLedger(tx, actor, {
              partyType: 'CUSTOMER',
              customerId: input.customerId,
              entryType: 'PAYMENT',
              referenceId: id,
              creditPaise: input.paidPaise,
              note: `Paid on Invoice #${created.number} (${input.method})`,
            });
          }
        }
        await audit(tx, actor, 'INVOICE_POSTED', id);
        return tx.invoice.findUniqueOrThrow({ where: { id }, ...invoiceRead });
      },
      { timeout: 15000 },
    );
  }

  @Post('invoices/:id/payments')
  @Roles('OWNER', 'ADMIN', 'BILLING')
  collect(
    @Current() actor: Actor,
    @Param('id', ParseUUIDPipe) invoiceId: string,
    @Body() input: Collection,
  ) {
    return this.db.$transaction(async (tx) => {
      await lock(tx, input.id);
      const existing = await tx.receipt.findUnique({ where: { id: input.id } });
      if (existing) {
        if (
          existing.invoiceId !== invoiceId ||
          existing.userId !== actor.userId ||
          existing.method !== input.method ||
          existing.amountPaise !== input.amountPaise
        )
          throw new ConflictException('This payment ID has already been used.');
      } else {
        const count = await tx.invoice.updateMany({
          where: { id: invoiceId, status: 'POSTED', duePaise: { gte: input.amountPaise } },
          data: { duePaise: { decrement: input.amountPaise } },
        });
        if (count.count !== 1)
          throw new ConflictException('Payment exceeds remaining balance. Refresh the bill.');
        await tx.receipt.create({
          data: { ...input, invoiceId, userId: actor.userId, sessionId: actor.sessionId },
        });
        const inv = await tx.invoice.findUniqueOrThrow({ where: { id: invoiceId } });
        if (inv.customerId) {
          await recordLedger(tx, actor, {
            partyType: 'CUSTOMER',
            customerId: inv.customerId,
            entryType: 'PAYMENT',
            referenceId: input.id,
            creditPaise: input.amountPaise,
            note: `Paid on Invoice #${inv.number} (${input.method})`,
          });
        }
        await audit(tx, actor, 'PAYMENT_RECEIVED', input.id);
      }
      return tx.invoice.findUniqueOrThrow({ where: { id: invoiceId }, ...invoiceRead });
    });
  }

  @Roles('OWNER', 'ADMIN')
  @Post('invoices/:id/cancel')
  cancel(
    @Current() actor: Actor,
    @Param('id', ParseUUIDPipe) id: string,
    @Body() input: CancelInvoiceInput,
  ) {
    return this.db.$transaction(async (tx) => {
      await lock(tx, id);
      const inv = await tx.invoice.findUniqueOrThrow({
        where: { id },
        include: { payments: true, returns: true },
      });
      if (inv.status === 'CANCELLED') throw new ConflictException('Invoice already cancelled.');
      if (inv.returns.length > 0)
        throw new ConflictException('Cannot cancel an invoice that already has returns.');
      const costs = inv.costs as { productId: string; units: number }[];
      for (const cost of costs) {
        await tx.product.update({
          where: { id: cost.productId },
          data: { stock: { increment: cost.units } },
        });
        await tx.stockMovement.create({
          data: {
            productId: cost.productId,
            delta: cost.units,
            reason: 'SALE_CANCEL',
            reference: id,
            userId: actor.userId,
            sessionId: actor.sessionId,
          },
        });
      }
      await tx.invoice.update({
        where: { id },
        data: {
          status: 'CANCELLED',
          cancelledAt: new Date(),
          cancelReason: input.reason,
          duePaise: 0,
        },
      });
      if (inv.customerId) {
        await recordLedger(tx, actor, {
          partyType: 'CUSTOMER',
          customerId: inv.customerId,
          entryType: 'INVOICE_CANCEL',
          referenceId: id,
          creditPaise: inv.totalPaise,
          note: `Cancelled Invoice #${inv.number}: ${input.reason}`,
        });
        const paidTotal = inv.payments.reduce((s, p) => s + p.amountPaise, 0);
        if (paidTotal > 0) {
          await recordLedger(tx, actor, {
            partyType: 'CUSTOMER',
            customerId: inv.customerId,
            entryType: 'PAYMENT_REVERSAL',
            referenceId: id,
            debitPaise: paidTotal,
            note: `Payment reversal for cancelled Invoice #${inv.number}`,
          });
        }
      }
      await audit(tx, actor, 'INVOICE_CANCELLED', id);
      return tx.invoice.findUniqueOrThrow({ where: { id }, ...invoiceRead });
    });
  }

  @Roles('OWNER', 'ADMIN', 'BILLING')
  @Post('invoices/:id/returns')
  returnSale(
    @Current() actor: Actor,
    @Param('id', ParseUUIDPipe) invoiceId: string,
    @Body() input: SaleReturnInput,
  ) {
    return this.db.$transaction(async (tx) => {
      await lock(tx, input.id);
      const existing = await tx.salesReturn.findUnique({ where: { id: input.id } });
      if (existing) return existing;
      const inv = await tx.invoice.findUniqueOrThrow({
        where: { id: invoiceId },
        include: { returns: true },
      });
      if (inv.status !== 'POSTED') throw new ConflictException('Cannot return a cancelled invoice.');
      const details = inv.details as { lines: any[] };
      const returnedSoFar = new Map<string, number>();
      for (const r of inv.returns) {
        const rDetails = r.details as { lines: any[] };
        for (const rl of rDetails.lines) {
          const k = `${rl.productId}:${key(rl.unit)}`;
          returnedSoFar.set(k, (returnedSoFar.get(k) ?? 0) + rl.quantity);
        }
      }
      let totalPaise = 0;
      const returnedLines: any[] = [];
      for (const reqLine of input.lines) {
        const orig = details.lines.find(
          (l) => l.productId === reqLine.productId && key(l.unit) === key(reqLine.unit),
        );
        if (!orig) throw new BadRequestException('Product/unit not found on this invoice.');
        const already = returnedSoFar.get(`${orig.productId}:${key(orig.unit)}`) ?? 0;
        if (reqLine.quantity + already > orig.quantity)
          throw new BadRequestException(`Return quantity exceeds sold quantity for ${orig.name}.`);
        const baseUnits = packUnits(orig.factor, reqLine.quantity);
        const unitTotal = rounded(orig.totalPaise, 1, orig.quantity);
        const amountPaise = unitTotal * reqLine.quantity;
        totalPaise += amountPaise;
        await tx.product.update({
          where: { id: orig.productId },
          data: { stock: { increment: baseUnits } },
        });
        await tx.stockMovement.create({
          data: {
            productId: orig.productId,
            delta: baseUnits,
            reason: 'SALE_RETURN',
            reference: `${input.id}:${orig.unit}`,
            userId: actor.userId,
            sessionId: actor.sessionId,
          },
        });
        returnedLines.push({ ...orig, quantity: reqLine.quantity, baseUnits, amountPaise });
      }
      const reduceDue = Math.min(inv.duePaise, totalPaise);
      if (reduceDue > 0) {
        await tx.invoice.update({
          where: { id: invoiceId },
          data: { duePaise: { decrement: reduceDue } },
        });
      }
      const ret = await tx.salesReturn.create({
        data: {
          id: input.id,
          invoiceId,
          totalPaise,
          reason: input.reason,
          details: { lines: returnedLines },
          userId: actor.userId,
          sessionId: actor.sessionId,
        },
      });
      if (inv.customerId) {
        await recordLedger(tx, actor, {
          partyType: 'CUSTOMER',
          customerId: inv.customerId,
          entryType: 'SALE_RETURN',
          referenceId: ret.id,
          creditPaise: totalPaise,
          note: `Sales return on Invoice #${inv.number}: ${input.reason}`,
        });
      }
      await audit(tx, actor, 'SALE_RETURN', ret.id);
      return ret;
    });
  }
}
