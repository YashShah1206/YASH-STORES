import {
  BadRequestException,
  Body,
  ConflictException,
  Controller,
  Delete,
  Get,
  Param,
  ParseUUIDPipe,
  Patch,
  Post,
  Put,
  Query,
  Header,
  HttpCode,
  StreamableFile,
} from '@nestjs/common';
import { Type } from 'class-transformer';
import { IsBoolean, IsIn, IsInt, IsOptional, IsUUID, Matches, Max, Min } from 'class-validator';
import { Current, Roles } from './access.js';
import { Actor, audit, Database } from './db.js';
import { Prisma } from './generated/prisma/client.js';
import { Optional, Text, Version, Whole } from './validation.js';
import { packUnits, productResponse, StockQuantity } from './stock.js';
import { key, Options, details, priceSelection, processPhotos, Quote, saveOptions } from './options.js';

class AdjustStock {
  @IsUUID('4') id!: string;
  @IsIn(['DAMAGED', 'INCREASE', 'DECREASE', 'SET']) type!: 'DAMAGED' | 'INCREASE' | 'DECREASE' | 'SET';
  @Text(24) unit!: string;
  @StockQuantity() quantity!: number;
  @Text(250) reason!: string;
}

class NewCategory {
  @Text(80) name!: string;
  @IsOptional() @IsUUID('4') parentId?: string;
}
class RenameCategory extends Version {
  @Text(80) name!: string;
}

@Controller('categories')
export class CategoriesController {
  constructor(private readonly db: Database) {}

  @Get()
  list() {
    return this.db.category.findMany({ omit: { nameKey: true }, orderBy: { nameKey: 'asc' } });
  }

  @Roles('OWNER', 'ADMIN')
  @Post()
  create(@Current() actor: Actor, @Body() input: NewCategory) {
    return this.db.$transaction(async (tx) => {
      if (input.parentId) {
        const parent = await tx.category.findUnique({ where: { id: input.parentId } });
        if (!parent || parent.parentId) throw new BadRequestException('Select a top-level category.');
      }
      const category = await tx.category.create({
        data: { ...input, nameKey: input.name.toLowerCase() },
        omit: { nameKey: true },
      });
      await audit(tx, actor, 'CATEGORY_CREATED', category.id);
      return category;
    });
  }

  @Roles('OWNER', 'ADMIN')
  @Patch(':id')
  rename(
    @Current() actor: Actor,
    @Param('id', ParseUUIDPipe) id: string,
    @Body() input: RenameCategory,
  ) {
    return this.db.$transaction(async (tx) => {
      const changes = await tx.category.updateMany({
        where: { id, version: input.version },
        data: { name: input.name, nameKey: input.name.toLowerCase(), version: { increment: 1 } },
      });
      if (!changes.count) throw new ConflictException('Category changed. Reload and retry.');
      await audit(tx, actor, 'CATEGORY_RENAMED', id);
      return tx.category.findUniqueOrThrow({ where: { id }, omit: { nameKey: true } });
    });
  }
}

class ProductFields extends Options {
  @IsOptional() @Text(8) @Matches(/^\d{4}(?:\d{2}){0,2}$/) hsn?: string | null;
  @IsOptional() @Whole() @Max(10000) gstBps?: number | null;
  @Optional() @IsBoolean() inclusive?: boolean;
  @Text(120) name!: string;
  @Text(40) @Matches(/^[a-zA-Z0-9._/-]+$/) sku!: string;
  @IsOptional() @Text(80) brand?: string;
  @IsOptional() @Text(500) description?: string;
  @IsOptional() @IsUUID('4') categoryId?: string;
  @Whole() purchasePaise!: number;
  @Whole() sellingPaise!: number;
  @Whole() wholesalePaise!: number;
  @StockQuantity() minStock!: number;
}
class NewProduct extends ProductFields {
  @Text(24) baseUnit!: string;
  @Optional() @StockQuantity() openingStock = 0;
}
class ReplaceProduct extends ProductFields {
  @IsBoolean() active!: boolean;
  @Whole(1) version!: number;
}
class Browse {
  @Optional() @IsIn(['all', 'low', 'out', 'available']) stock = 'all';
  @Optional() @Text(120, 0) q?: string;
  @Optional() @IsUUID('4') categoryId?: string;
  @Optional() @IsIn(['active', 'archived', 'all']) status: string = 'active';
  @Type(() => Number) @IsInt() @Min(1) @Max(100) limit = 50;
  @Type(() => Number) @Whole() offset = 0;
}

function fields(input: ProductFields) {
  return {
    hsn: input.hsn,
    gstBps: input.gstBps,
    inclusive: input.inclusive,
    barcode: input.barcode,
    sku: input.sku.toUpperCase(),
    name: input.name,
    nameKey: input.name.toLowerCase(),
    categoryId: input.categoryId ?? null,
    brand: input.brand ?? null,
    description: input.description ?? null,
    purchasePaise: input.purchasePaise,
    sellingPaise: input.sellingPaise,
    wholesalePaise: input.wholesalePaise,
    minStock: input.minStock,
  };
}

const hidden = (actor: Actor) => ({
  nameKey: true,
  purchasePaise: actor.role === 'BILLING' || actor.role === 'VIEWER',
});

@Controller('products')
export class ProductsController {
  constructor(private readonly db: Database) {}

  @Get()
  async list(@Current() actor: Actor, @Query() query: Browse) {
    const { status, categoryId, offset, limit } = query;
    const q = query.q?.replace(/[\\%_]/g, '\\$&');
    const where: Prisma.ProductWhereInput = {
      active: status === 'all' ? undefined : status === 'active',
      stock:
        query.stock === 'out'
          ? 0
          : query.stock === 'low'
            ? { gt: 0, lte: this.db.product.fields.minStock }
            : query.stock === 'available'
              ? { gt: 0 }
              : undefined,
      category: categoryId ? { OR: [{ id: categoryId }, { parentId: categoryId }] } : undefined,
      OR: q
        ? [
            { aliases: { some: { key: { contains: q.toLowerCase() } } } },
            { brand: { contains: q, mode: 'insensitive' } },
          ]
        : undefined,
    };
    const [total, items] = await Promise.all([
      this.db.product.count({ where }),
      this.db.product.findMany({
        where,
        include: details(actor),
        omit: hidden(actor),
        orderBy: { nameKey: 'asc' },
        take: limit,
        skip: offset,
      }),
    ]);
    const suggestions =
      total === 0 &&
      query.q &&
      query.q.length >= 2 &&
      !categoryId &&
      status === 'active' &&
      query.stock === 'all'
        ? await this.db.$queryRaw`SELECT p.id, p.name, p.sku, p.version
          FROM products p JOIN product_aliases a ON p.id=a."productId"
          WHERE p.active
          GROUP BY p.id HAVING max(similarity(a.key,${query.q.toLowerCase()})) >= 0.18
          ORDER BY max(similarity(a.key,${query.q.toLowerCase()})) DESC, p.name LIMIT 5`
        : [];
    return { total, items: items.map(productResponse), offset, limit, suggestions };
  }

  @Get('summary')
  async summary(@Current() actor: Actor) {
    const [row] = await this.db.$queryRaw<{ total: number; low: number; out: number; value: string }[]>`
      SELECT COUNT(*)::int total, (COUNT(*) FILTER(WHERE stock>0 AND stock<="minStock"))::int low,
        (COUNT(*) FILTER(WHERE stock=0))::int AS out,
        ROUND(COALESCE(SUM(stock*"purchasePaise"),0))::text AS value
      FROM products WHERE active`;
    const [sales] = await this.db.$queryRaw<{ sales: string; unpaid: string; bills: number }[]>`
      SELECT COALESCE(SUM("totalPaise") FILTER(WHERE "createdAt">=day),0)::text sales,
        (COUNT(*) FILTER(WHERE "createdAt">=day))::int bills,COALESCE(SUM("duePaise"),0)::text unpaid
      FROM invoices CROSS JOIN (SELECT date_trunc('day', now() AT TIME ZONE 'Asia/Kolkata') AT TIME ZONE 'Asia/Kolkata' AS day) AS t`;
    return {
      ...sales,
      total: row!.total,
      low: row!.low,
      out: row!.out,
      valuePaise: ['OWNER', 'ADMIN'].includes(actor.role) ? row!.value : undefined,
    };
  }

  @Get(':id/photos/:photo')
  @Header('Cache-Control', 'private, no-store')
  async photo(@Param('id', ParseUUIDPipe) productId: string, @Param('photo', ParseUUIDPipe) id: string) {
    const image = await this.db.productPhoto.findUniqueOrThrow({
      where: { id, productId },
      select: { data: true },
    });
    return new StreamableFile(image.data, { type: 'image/jpeg' });
  }

  @Roles('OWNER', 'ADMIN')
  @Get(':id/prices')
  history(@Param('id', ParseUUIDPipe) productId: string) {
    return this.db.productPrice.findMany({
      where: { productId },
      orderBy: { createdAt: 'desc' },
      take: 100,
    });
  }

  @Post(':id/quote')
  @HttpCode(200)
  async quote(@Current() actor: Actor, @Param('id', ParseUUIDPipe) id: string, @Body() body: Quote) {
    const product = await this.db.product.findUniqueOrThrow({
      where: { id },
      include: { packs: true, rates: true },
    });
    return priceSelection(product, body, actor);
  }

  @Get(':id')
  async get(@Current() actor: Actor, @Param('id', ParseUUIDPipe) id: string) {
    const product = await this.db.product.findUniqueOrThrow({
      where: { id },
      omit: hidden(actor),
      include: details(actor),
    });
    return productResponse(product);
  }

  @Roles('OWNER', 'ADMIN')
  @Post()
  async create(@Current() actor: Actor, @Body() input: NewProduct) {
    const images = await processPhotos(input);
    return this.db.$transaction(async (tx) => {
      const product = await tx.product.create({
        data: { ...fields(input), baseUnit: input.baseUnit, stock: input.openingStock },
        include: details(actor),
      });
      if (product.stock.gt(0)) {
        await tx.stockMovement.create({
          data: {
            productId: product.id,
            delta: product.stock,
            reason: 'OPENING',
            reference: product.id,
            userId: actor.userId,
            sessionId: actor.sessionId,
          },
        });
      }
      return saveOptions(tx, product, input, images, actor);
    });
  }

  @Roles('OWNER', 'ADMIN')
  @Put(':id')
  async replace(
    @Current() actor: Actor,
    @Param('id', ParseUUIDPipe) id: string,
    @Body() input: ReplaceProduct,
  ) {
    const images = await processPhotos(input);
    return this.db.$transaction(async (tx) => {
      const previous = await tx.product.findUniqueOrThrow({ where: { id }, include: details(actor) });
      const changes = await tx.product.updateMany({
        where: { id, version: input.version },
        data: { ...fields(input), active: input.active, version: { increment: 1 } },
      });
      if (!changes.count) throw new ConflictException('Product changed. Reload and retry.');
      const product = await tx.product.findUniqueOrThrow({ where: { id }, include: details(actor) });
      return saveOptions(tx, product, input, images, actor, previous);
    });
  }

  @Roles('OWNER', 'ADMIN')
  @Get(':id/movements')
  async movements(@Param('id', ParseUUIDPipe) productId: string) {
    const movements = await this.db.stockMovement.findMany({
      where: { productId },
      orderBy: { createdAt: 'desc' },
      take: 100,
    });
    return movements.map((m) => ({ ...m, delta: m.delta.toNumber() }));
  }

  @Roles('OWNER', 'ADMIN')
  @Post(':id/adjust')
  adjust(
    @Current() actor: Actor,
    @Param('id', ParseUUIDPipe) productId: string,
    @Body() input: AdjustStock,
  ) {
    return this.db.$transaction(async (tx) => {
      const existing = await tx.stockMovement.findFirst({
        where: { productId, reference: input.id },
      });
      if (existing) {
        return productResponse(await tx.product.findUniqueOrThrow({
          where: { id: productId }, include: details(actor), omit: hidden(actor),
        }));
      }
      const product = await tx.product.findUniqueOrThrow({
        where: { id: productId },
        include: { packs: true },
      });
      const units = [{ unit: product.baseUnit, factor: 1 }, ...product.packs];
      const pack = units.find((u) => key(u.unit) === key(input.unit));
      if (!pack) throw new BadRequestException('Select a valid unit for this product.');
      if (pack.unit !== product.baseUnit && !Number.isInteger(input.quantity))
        throw new BadRequestException('Enter a whole number of packs.');
      const baseUnits = packUnits(pack.factor, input.quantity);
      if (input.type !== 'SET' && baseUnits <= 0)
        throw new BadRequestException('Quantity must be greater than zero.');
      const delta =
        input.type === 'SET'
          ? new Prisma.Decimal(baseUnits).minus(product.stock).toNumber()
          : input.type === 'INCREASE'
            ? baseUnits
            : -baseUnits;
      if (input.type === 'SET') {
        await tx.product.update({
          where: { id: productId },
          data: { stock: baseUnits },
        });
      } else if (delta < 0) {
        const updated = await tx.product.updateMany({
          where: { id: productId, stock: { gte: baseUnits } },
          data: { stock: { decrement: baseUnits } },
        });
        if (updated.count !== 1)
          throw new ConflictException('Insufficient stock for this adjustment.');
      } else {
        await tx.product.update({
          where: { id: productId },
          data: { stock: { increment: baseUnits } },
        });
      }
      if (delta !== 0 || input.type !== 'SET') {
        await tx.stockMovement.create({
          data: {
            productId,
            delta,
            reason: input.type === 'DAMAGED' ? 'DAMAGED' : `ADJUSTMENT:${input.reason}`,
            reference: input.id,
            userId: actor.userId,
            sessionId: actor.sessionId,
          },
        });
      }
      await audit(tx, actor, input.type === 'DAMAGED' ? 'STOCK_DAMAGED' : 'STOCK_ADJUSTED', productId);
      return productResponse(await tx.product.findUniqueOrThrow({
        where: { id: productId },
        omit: hidden(actor),
        include: details(actor),
      }));
    });
  }

  @Roles('OWNER', 'ADMIN')
  @Delete(':id')
  remove(@Current() actor: Actor, @Param('id', ParseUUIDPipe) id: string) {
    return this.db.$transaction(async (tx) => {
      await tx.product.findUniqueOrThrow({ where: { id } });
      const [inv] = await tx.$queryRaw<{ c: number }[]>`
        SELECT COUNT(*)::int AS c FROM invoices
        WHERE EXISTS (
          SELECT 1 FROM jsonb_array_elements(COALESCE(details->'lines', '[]'::jsonb)) AS l
          WHERE l->>'productId' = ${id}
        )`;
      const [pur] = await tx.$queryRaw<{ c: number }[]>`
        SELECT COUNT(*)::int AS c FROM purchases
        WHERE EXISTS (
          SELECT 1 FROM jsonb_array_elements(COALESCE(details->'lines', '[]'::jsonb)) AS l
          WHERE l->>'productId' = ${id}
        )`;
      if ((inv?.c ?? 0) > 0 || (pur?.c ?? 0) > 0) {
        await tx.product.update({
          where: { id },
          data: { active: false, version: { increment: 1 } },
        });
        await audit(tx, actor, 'PRODUCT_ARCHIVED', id);
        return { deleted: false, archived: true, id };
      }
      await tx.productAlias.deleteMany({ where: { productId: id } });
      await tx.productPack.deleteMany({ where: { productId: id } });
      await tx.productRate.deleteMany({ where: { productId: id } });
      await tx.productPrice.deleteMany({ where: { productId: id } });
      await tx.productPhoto.deleteMany({ where: { productId: id } });
      await tx.stockMovement.deleteMany({ where: { productId: id } });
      await tx.product.delete({ where: { id } });
      await audit(tx, actor, 'PRODUCT_DELETED', id);
      return { deleted: true, archived: false, id };
    });
  }
}
