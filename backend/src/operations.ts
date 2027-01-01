import {
  BadRequestException,
  Body,
  ConflictException,
  Controller,
  Delete,
  Get,
  Header,
  Param,
  ParseUUIDPipe,
  Patch,
  Post,
  Query,
  StreamableFile,
} from '@nestjs/common';
import { Type } from 'class-transformer';
import {
  ArrayMaxSize,
  ArrayMinSize,
  IsArray,
  IsDateString,
  IsIn,
  IsOptional,
  IsString,
  IsUUID,
  Matches,
  Max,
  MaxLength,
  ValidateNested,
} from 'class-validator';
import { randomUUID } from 'node:crypto';
import sharp from 'sharp';
import { Current, Roles } from './access.js';
import { Actor, audit, Database } from './db.js';
import { Prisma } from './generated/prisma/client.js';
import { key } from './options.js';
import { packUnits } from './stock.js';
import { Optional, Text, Version, Whole } from './validation.js';

type Tx = Prisma.TransactionClient;
const methods = ['CASH', 'UPI', 'BANK'] as const;
const expenseCategories = [
  'TRANSPORT',
  'DELIVERY',
  'STAFF',
  'ELECTRICITY',
  'MAINTENANCE',
  'OTHER',
] as const;

export async function recordLedger(
  tx: Tx,
  actor: Actor,
  params: {
    partyType: 'CUSTOMER' | 'SUPPLIER';
    customerId?: string;
    supplierId?: string;
    entryType: string;
    referenceId: string;
    debitPaise?: number;
    creditPaise?: number;
    note?: string;
  },
) {
  return tx.ledgerEntry.create({
    data: {
      id: randomUUID(),
      partyType: params.partyType,
      customerId: params.customerId,
      supplierId: params.supplierId,
      entryType: params.entryType,
      referenceId: params.referenceId,
      debitPaise: params.debitPaise ?? 0,
      creditPaise: params.creditPaise ?? 0,
      note: params.note,
      userId: actor.userId,
      sessionId: actor.sessionId,
    },
  });
}

class SupplierInput {
  @Text(120) name!: string;
  @Text(80) code!: string;
  @IsOptional() @Text(80) contactName?: string;
  @IsOptional() @Text(20) @Matches(/^[+0-9 -]{6,20}$/) phone?: string;
  @IsOptional() @Text(15, 15) @Matches(/^[A-Z0-9]{15}$/) gstin?: string;
  @IsOptional() @Text(250) address?: string;
  @Optional() @Whole() openingBalancePaise = 0;
}

class EditSupplier extends Version {
  @Optional() @Text(120) name?: string;
  @Optional() @Text(80) contactName?: string | null;
  @IsOptional() @Text(20) @Matches(/^[+0-9 -]{6,20}$/) phone?: string | null;
  @IsOptional() @Text(15, 15) @Matches(/^[A-Z0-9]{15}$/) gstin?: string | null;
  @IsOptional() @Text(250) address?: string | null;
}

class PurchaseLine {
  @IsUUID('4') productId!: string;
  @Text(24) unit!: string;
  @Whole(1) quantity!: number;
  @Whole() unitPricePaise!: number;
  @Optional() @Whole() @Max(10000) gstBps = 0;
}

class NewPurchase {
  @IsUUID('4') id!: string;
  @IsUUID('4') supplierId!: string;
  @IsOptional() @Text(60) supplierInvoice?: string;
  @IsArray()
  @ArrayMinSize(1)
  @ArrayMaxSize(100)
  @ValidateNested({ each: true })
  @Type(() => PurchaseLine)
  lines!: PurchaseLine[];
  @Optional() @Whole() discountPaise = 0;
  @Optional() @IsIn(['NORMAL', 'LOCAL', 'INTERSTATE']) tax: 'NORMAL' | 'LOCAL' | 'INTERSTATE' =
    'NORMAL';
  @IsIn([...methods, 'CREDIT']) method!: string;
  @Whole() paidPaise!: number;
}

class SupplierPaymentInput {
  @IsUUID('4') id!: string;
  @Whole(1) amountPaise!: number;
  @IsIn(methods) method!: string;
  @IsOptional() @Text(200) notes?: string;
}

class ReturnLineInput {
  @IsUUID('4') productId!: string;
  @Text(24) unit!: string;
  @Whole(1) quantity!: number;
}

class PurchaseReturnInput {
  @IsUUID('4') id!: string;
  @Text(250) reason!: string;
  @IsArray()
  @ArrayMinSize(1)
  @ArrayMaxSize(100)
  @ValidateNested({ each: true })
  @Type(() => ReturnLineInput)
  lines!: ReturnLineInput[];
}

class NewExpense {
  @IsIn(expenseCategories) category!: (typeof expenseCategories)[number];
  @Whole(1) amountPaise!: number;
  @IsDateString() expenseDate!: string;
  @IsIn(methods) method!: (typeof methods)[number];
  @Text(250) description!: string;
  @Optional() @IsString() @MaxLength(1400000) receiptUpload?: string;
}

class ExpenseFilter {
  @Optional() @IsIn(expenseCategories) category?: string;
}

@Controller('suppliers')
export class SuppliersController {
  constructor(private readonly db: Database) {}

  @Get()
  list() {
    return this.db.$queryRaw`
      SELECT s.*,
        COALESCE(SUM(l."creditPaise" - l."debitPaise"), 0)::text AS "outstandingPaise"
      FROM suppliers s
      LEFT JOIN ledger_entries l ON s.id = l."supplierId"
      GROUP BY s.id
      ORDER BY s.name, s.code`;
  }

  @Roles('OWNER', 'ADMIN')
  @Post()
  create(@Current() actor: Actor, @Body() input: SupplierInput) {
    return this.db.$transaction(async (tx) => {
      const created = await tx.supplier.create({
        data: {
          id: randomUUID(),
          name: input.name,
          code: key(input.code),
          contactName: input.contactName,
          phone: input.phone,
          gstin: input.gstin,
          address: input.address,
          openingBalancePaise: input.openingBalancePaise,
        },
      });
      if (input.openingBalancePaise > 0) {
        await recordLedger(tx, actor, {
          partyType: 'SUPPLIER',
          supplierId: created.id,
          entryType: 'OPENING',
          referenceId: created.id,
          creditPaise: input.openingBalancePaise,
          note: 'Opening balance',
        });
      }
      await audit(tx, actor, 'SUPPLIER_CREATED', created.id);
      return created;
    });
  }

  @Roles('OWNER', 'ADMIN')
  @Patch(':id')
  update(
    @Current() actor: Actor,
    @Param('id', ParseUUIDPipe) id: string,
    @Body() input: EditSupplier,
  ) {
    const { version, ...rest } = input;
    return this.db.$transaction(async (tx) => {
      const changes = await tx.supplier.updateMany({
        where: { id, version },
        data: { ...rest, version: { increment: 1 } },
      });
      if (!changes.count) throw new ConflictException('Supplier changed. Reload and retry.');
      await audit(tx, actor, 'SUPPLIER_UPDATED', id);
      return tx.supplier.findUniqueOrThrow({ where: { id } });
    });
  }

  @Get(':id/ledger')
  async ledger(@Param('id', ParseUUIDPipe) id: string) {
    const supplier = await this.db.supplier.findUniqueOrThrow({ where: { id } });
    const entries = await this.db.ledgerEntry.findMany({
      where: { supplierId: id },
      orderBy: { createdAt: 'asc' },
    });
    const balancePaise = entries.reduce((sum, e) => sum + e.creditPaise - e.debitPaise, 0);
    return { supplier, balancePaise: String(balancePaise), entries };
  }

  @Roles('OWNER', 'ADMIN')
  @Post(':id/payments')
  pay(
    @Current() actor: Actor,
    @Param('id', ParseUUIDPipe) supplierId: string,
    @Body() input: SupplierPaymentInput,
  ) {
    return this.db.$transaction(async (tx) => {
      await tx.$queryRaw`SELECT 1 FROM pg_advisory_xact_lock(hashtextextended(${input.id}::text,0))`;
      const existing = await tx.supplierPayment.findUnique({ where: { id: input.id } });
      if (existing) {
        if (existing.supplierId !== supplierId || existing.amountPaise !== input.amountPaise)
          throw new ConflictException('This payment ID has already been used.');
        return existing;
      }
      await tx.supplier.findUniqueOrThrow({ where: { id: supplierId } });
      let remaining = input.amountPaise;
      const openPurchases = await tx.purchase.findMany({
        where: { supplierId, duePaise: { gt: 0 } },
        orderBy: { createdAt: 'asc' },
      });
      for (const p of openPurchases) {
        if (remaining <= 0) break;
        const allocate = Math.min(remaining, p.duePaise);
        await tx.purchase.update({
          where: { id: p.id },
          data: { duePaise: { decrement: allocate } },
        });
        remaining -= allocate;
      }
      const payment = await tx.supplierPayment.create({
        data: {
          id: input.id,
          supplierId,
          amountPaise: input.amountPaise,
          method: input.method,
          notes: input.notes,
          userId: actor.userId,
          sessionId: actor.sessionId,
        },
      });
      await recordLedger(tx, actor, {
        partyType: 'SUPPLIER',
        supplierId,
        entryType: 'SUPPLIER_PAYMENT',
        referenceId: payment.id,
        debitPaise: input.amountPaise,
        note: input.notes ?? `Payment (${input.method})`,
      });
      await audit(tx, actor, 'SUPPLIER_PAYMENT', payment.id);
      return payment;
    });
  }
}

@Controller('purchases')
export class PurchasesController {
  constructor(private readonly db: Database) {}

  @Get()
  list(@Query('supplierId') supplierId?: string) {
    return this.db.purchase.findMany({
      where: supplierId ? { supplierId } : undefined,
      include: {
        supplier: { select: { id: true, name: true, code: true } },
        payments: { orderBy: { createdAt: 'asc' } },
        returns: { orderBy: { createdAt: 'asc' } },
      },
      take: 100,
      orderBy: { number: 'desc' },
    });
  }

  @Get(':id')
  get(@Param('id', ParseUUIDPipe) id: string) {
    return this.db.purchase.findUniqueOrThrow({
      where: { id },
      include: {
        supplier: true,
        payments: { orderBy: { createdAt: 'asc' } },
        returns: { orderBy: { createdAt: 'asc' } },
      },
    });
  }

  @Roles('OWNER', 'ADMIN')
  @Post()
  create(@Current() actor: Actor, @Body() input: NewPurchase) {
    return this.db.$transaction(
      async (tx) => {
        await tx.$queryRaw`SELECT 1 FROM pg_advisory_xact_lock(hashtextextended(${input.id}::text,0))`;
        const existing = await tx.purchase.findUnique({ where: { id: input.id } });
        if (existing) {
          if (existing.supplierId !== input.supplierId)
            throw new ConflictException('This purchase ID has already been used.');
          return existing;
        }
        const supplier = await tx.supplier.findUniqueOrThrow({ where: { id: input.supplierId } });
        const productIds = [...new Set(input.lines.map((l) => l.productId))];
        const products = await tx.product.findMany({
          where: { id: { in: productIds } },
          include: { packs: true },
        });
        let subtotalPaise = 0;
        let taxPaise = 0;
        const resolvedLines = input.lines.map((line) => {
          const product = products.find((p) => p.id === line.productId);
          if (!product) throw new BadRequestException('Product not found.');
          const units = [{ unit: product.baseUnit, factor: 1 }, ...product.packs];
          const pack = units.find((u) => key(u.unit) === key(line.unit));
          if (!pack) throw new BadRequestException(`Invalid unit ${line.unit} for ${product.name}.`);
          const baseUnits = packUnits(pack.factor, line.quantity);
          const amountPaise = line.unitPricePaise * line.quantity;
          if (!Number.isSafeInteger(amountPaise) || amountPaise > 2147483647)
            throw new BadRequestException('Line amount too large.');
          subtotalPaise += amountPaise;
          return {
            productId: product.id,
            name: product.name,
            sku: product.sku,
            unit: pack.unit,
            factor: Number(pack.factor),
            quantity: line.quantity,
            baseUnits,
            unitPricePaise: line.unitPricePaise,
            amountPaise,
            gstBps: input.tax === 'NORMAL' ? 0 : line.gstBps,
          };
        });
        if (input.discountPaise >= subtotalPaise)
          throw new BadRequestException('Discount must be smaller than subtotal.');
        const netTotal = subtotalPaise - input.discountPaise;
        if (input.tax !== 'NORMAL') {
          for (const l of resolvedLines) {
            const lineShare = Math.round((l.amountPaise / subtotalPaise) * netTotal);
            taxPaise += Math.round((lineShare * l.gstBps) / 10000);
          }
        }
        const totalPaise = netTotal + taxPaise;
        const duePaise = totalPaise - input.paidPaise;
        if (duePaise < 0 || (input.method === 'CREDIT') !== (input.paidPaise === 0))
          throw new BadRequestException('Check payment mode and amount.');

        const who = { userId: actor.userId, sessionId: actor.sessionId };
        const purchase = await tx.purchase.create({
          data: {
            id: input.id,
            supplierId: supplier.id,
            supplierInvoice: input.supplierInvoice,
            ...who,
            totalPaise,
            duePaise,
            details: {
              supplier: { name: supplier.name, code: supplier.code, gstin: supplier.gstin },
              tax: input.tax,
              subtotalPaise,
              discountPaise: input.discountPaise,
              taxPaise,
              totalPaise,
              lines: resolvedLines,
            },
          },
        });
        for (const l of resolvedLines) {
          await tx.product.update({
            where: { id: l.productId },
            data: { stock: { increment: l.baseUnits } },
          });
          await tx.stockMovement.create({
            data: {
              ...who,
              productId: l.productId,
              delta: l.baseUnits,
              reason: 'PURCHASE',
              reference: `${input.id}:${l.unit}`,
            },
          });
        }
        await recordLedger(tx, actor, {
          partyType: 'SUPPLIER',
          supplierId: supplier.id,
          entryType: 'PURCHASE',
          referenceId: purchase.id,
          creditPaise: totalPaise,
          note: input.supplierInvoice ? `Purchase #${input.supplierInvoice}` : `Purchase #${purchase.number}`,
        });
        if (input.paidPaise > 0) {
          const payment = await tx.supplierPayment.create({
            data: {
              id: randomUUID(),
              supplierId: supplier.id,
              purchaseId: purchase.id,
              amountPaise: input.paidPaise,
              method: input.method,
              ...who,
            },
          });
          await recordLedger(tx, actor, {
            partyType: 'SUPPLIER',
            supplierId: supplier.id,
            entryType: 'SUPPLIER_PAYMENT',
            referenceId: payment.id,
            debitPaise: input.paidPaise,
            note: `Paid on Purchase #${purchase.number}`,
          });
        }
        await audit(tx, actor, 'PURCHASE_CREATED', purchase.id);
        return tx.purchase.findUniqueOrThrow({
          where: { id: purchase.id },
          include: { supplier: true, payments: true, returns: true },
        });
      },
      { timeout: 15000 },
    );
  }

  @Roles('OWNER', 'ADMIN')
  @Post(':id/returns')
  returnPurchase(
    @Current() actor: Actor,
    @Param('id', ParseUUIDPipe) purchaseId: string,
    @Body() input: PurchaseReturnInput,
  ) {
    return this.db.$transaction(async (tx) => {
      await tx.$queryRaw`SELECT 1 FROM pg_advisory_xact_lock(hashtextextended(${input.id}::text,0))`;
      const existing = await tx.purchaseReturn.findUnique({ where: { id: input.id } });
      if (existing) return existing;
      const purchase = await tx.purchase.findUniqueOrThrow({ where: { id: purchaseId } });
      const details = purchase.details as { lines: any[] };
      let totalPaise = 0;
      const returnedLines: any[] = [];
      for (const reqLine of input.lines) {
        const orig = details.lines.find(
          (l) => l.productId === reqLine.productId && key(l.unit) === key(reqLine.unit),
        );
        if (!orig || reqLine.quantity > orig.quantity)
          throw new BadRequestException('Return quantity exceeds purchased quantity.');
        const baseUnits = packUnits(orig.factor, reqLine.quantity);
        const amountPaise = orig.unitPricePaise * reqLine.quantity;
        totalPaise += amountPaise;
        const updated = await tx.product.updateMany({
          where: { id: orig.productId, stock: { gte: baseUnits } },
          data: { stock: { decrement: baseUnits } },
        });
        if (updated.count !== 1)
          throw new ConflictException(`Insufficient stock for ${orig.name} to return.`);
        await tx.stockMovement.create({
          data: {
            productId: orig.productId,
            delta: -baseUnits,
            reason: 'PURCHASE_RETURN',
            reference: `${input.id}:${orig.unit}`,
            userId: actor.userId,
            sessionId: actor.sessionId,
          },
        });
        returnedLines.push({ ...orig, quantity: reqLine.quantity, baseUnits, amountPaise });
      }
      const reduceDue = Math.min(purchase.duePaise, totalPaise);
      if (reduceDue > 0) {
        await tx.purchase.update({
          where: { id: purchaseId },
          data: { duePaise: { decrement: reduceDue } },
        });
      }
      const ret = await tx.purchaseReturn.create({
        data: {
          id: input.id,
          purchaseId,
          totalPaise,
          reason: input.reason,
          details: { lines: returnedLines },
          userId: actor.userId,
          sessionId: actor.sessionId,
        },
      });
      await recordLedger(tx, actor, {
        partyType: 'SUPPLIER',
        supplierId: purchase.supplierId,
        entryType: 'PURCHASE_RETURN',
        referenceId: ret.id,
        debitPaise: totalPaise,
        note: `Purchase return: ${input.reason}`,
      });
      await audit(tx, actor, 'PURCHASE_RETURN', ret.id);
      return ret;
    });
  }
}

@Controller('expenses')
export class ExpensesController {
  constructor(private readonly db: Database) {}

  @Get()
  list(@Query() filter: ExpenseFilter) {
    return this.db.expense.findMany({
      where: filter.category ? { category: filter.category } : undefined,
      omit: { receiptData: true },
      orderBy: { expenseDate: 'desc' },
      take: 100,
    });
  }

  @Roles('OWNER', 'ADMIN', 'BILLING')
  @Post()
  async create(@Current() actor: Actor, @Body() input: NewExpense) {
    let receiptData: Buffer<ArrayBuffer> | undefined;
    if (input.receiptUpload) {
      try {
        const raw = Buffer.from(input.receiptUpload, 'base64');
        if (raw.length > 1048576) throw new Error();
        receiptData = Buffer.from(
          await sharp(raw, { limitInputPixels: 16000000, failOn: 'error' })
            .rotate()
            .resize(1200, 1200, { fit: 'inside', withoutEnlargement: true })
            .jpeg({ quality: 80 })
            .toBuffer(),
        );
      } catch {
        throw new BadRequestException('Use a valid JPEG, PNG or WebP receipt up to 1 MB.');
      }
    }
    return this.db.$transaction(async (tx) => {
      const expense = await tx.expense.create({
        data: {
          id: randomUUID(),
          category: input.category,
          amountPaise: input.amountPaise,
          expenseDate: new Date(input.expenseDate),
          method: input.method,
          description: input.description,
          receiptData,
          userId: actor.userId,
          sessionId: actor.sessionId,
        },
        omit: { receiptData: true },
      });
      await audit(tx, actor, 'EXPENSE_CREATED', expense.id);
      return { ...expense, hasReceipt: Boolean(receiptData) };
    });
  }

  @Get(':id/receipt')
  @Header('Cache-Control', 'private, no-store')
  async receipt(@Param('id', ParseUUIDPipe) id: string) {
    const exp = await this.db.expense.findUniqueOrThrow({
      where: { id },
      select: { receiptData: true },
    });
    if (!exp.receiptData) throw new BadRequestException('No receipt attached.');
    return new StreamableFile(exp.receiptData, { type: 'image/jpeg' });
  }

  @Roles('OWNER', 'ADMIN')
  @Delete(':id')
  async remove(@Current() actor: Actor, @Param('id', ParseUUIDPipe) id: string) {
    await this.db.$transaction(async (tx) => {
      await tx.expense.delete({ where: { id } });
      await audit(tx, actor, 'EXPENSE_DELETED', id);
    });
    return { deleted: true };
  }
}
