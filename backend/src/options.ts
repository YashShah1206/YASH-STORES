import { BadRequestException, ConflictException, ForbiddenException } from '@nestjs/common';
import { Type } from 'class-transformer';
import {
  ArrayMaxSize,
  ArrayMinSize,
  IsArray,
  IsIn,
  IsOptional,
  IsString,
  IsUUID,
  MaxLength,
  ValidateNested,
} from 'class-validator';
import sharp from 'sharp';
import { Actor, audit } from './db.js';
import { Prisma } from './generated/prisma/client.js';
import { clean, Optional, Text, Whole } from './validation.js';
import { numericPacks, packUnits, priceForUnits, productResponse, StockQuantity } from './stock.js';

export class Pack {
  @Text(24) unit!: string;
  @StockQuantity(0.001) factor!: number;
}
export class Rate {
  @Text(24) unit!: string;
  @Optional() @Text(80, 0) retailer = '';
  @Whole(1) minimum!: number;
  @Whole() pricePaise!: number;
}
export class Options {
  @IsOptional() @Text(80) barcode?: string | null;
  @Optional()
  @IsArray()
  @ArrayMaxSize(60)
  @IsString({ each: true })
  @MaxLength(120, { each: true })
  aliases?: string[];
  @Optional()
  @IsArray()
  @ArrayMaxSize(20)
  @ValidateNested({ each: true })
  @Type(() => Pack)
  packs?: Pack[];
  @Optional()
  @IsArray()
  @ArrayMaxSize(200)
  @ValidateNested({ each: true })
  @Type(() => Rate)
  rates?: Rate[];
  @Optional() @IsArray() @ArrayMaxSize(5) @IsUUID('4', { each: true }) photoIds?: string[];
  @Optional()
  @IsArray()
  @ArrayMaxSize(5)
  @IsString({ each: true })
  @MaxLength(1400000, { each: true })
  uploads?: string[];
}

const aliasFields = {
  where: { kind: 'ALIAS' },
  select: { label: true },
  orderBy: { label: 'asc' },
} as const;
export function details(actor: Actor) {
  const privileged = actor.role === 'ADMIN' || actor.role === 'OWNER';
  return {
    aliases: aliasFields,
    packs: { select: { unit: true, factor: true }, orderBy: { factor: 'asc' } },
    rates: {
      where: privileged ? {} : { retailer: '' },
      select: { unit: true, minimum: true, pricePaise: true, retailer: true },
      orderBy: [{ unit: 'asc' }, { retailer: 'asc' }, { minimum: 'asc' }],
    },
    photos: { select: { id: true, thumb: true }, orderBy: [{ createdAt: 'asc' }, { id: 'asc' }] },
    category: { select: { name: true, parent: { select: { name: true } } } },
  } satisfies Prisma.ProductInclude;
}

export const key = (name: string) => clean(name).toLowerCase();
export async function processPhotos(input: Options) {
  const images: { data: Buffer<ArrayBuffer>; thumb: string }[] = [];
  for (const upload of input.uploads ?? []) {
    try {
      const cleaned = upload.replace(/\s+/g, '');
      const raw = Buffer.from(cleaned, 'base64');
      if (!raw.length || raw.length > 1048576 || raw.toString('base64') !== cleaned) throw new Error();
      const image = sharp(raw, { limitInputPixels: 16000000, failOn: 'error' });
      if (!['jpeg', 'png', 'webp'].includes((await image.metadata()).format ?? '')) throw new Error();
      const data = await image
        .rotate()
        .resize(1200, 1200, { fit: 'inside', withoutEnlargement: true })
        .jpeg({ quality: 82 })
        .toBuffer();
      const thumb = (
        await sharp(data)
          .resize(360, 360, { fit: 'contain', background: '#ffffff' })
          .jpeg({ quality: 86, mozjpeg: true })
          .toBuffer()
      ).toString('base64');
      images.push({ data: Buffer.from(data), thumb });
    } catch {
      throw new BadRequestException('Use a valid JPEG, PNG or WebP photo up to 1 MB.');
    }
  }
  return images;
}

type Product = Prisma.ProductGetPayload<{ include: ReturnType<typeof details> }>;
export async function saveOptions(
  tx: Prisma.TransactionClient,
  product: Product,
  input: Options,
  images: Awaited<ReturnType<typeof processPhotos>>,
  actor: Actor,
  previous?: Product,
) {
  const productId = product.id;
  const keys = new Map<string, { label: string; kind: string; key: string; productId: string }>();
  function register(kind: string, label: string) {
    label = clean(label);
    const value = key(label);
    if (!value || label.length > 120 || /[\x00-\x1f]/.test(label))
      throw new BadRequestException('Check the alternative names.');
    if (keys.has(value)) {
      if (kind === 'ALIAS')
        throw new ConflictException('This name is already registered on this product.');
      return;
    }
    keys.set(value, { label, kind, key: value, productId });
  }
  register('NAME', product.name);
  register('SKU', product.sku);
  if (product.barcode) register('BARCODE', product.barcode);
  for (const name of input.aliases ?? product.aliases.map((a) => a.label)) register('ALIAS', name);
  await tx.productAlias.deleteMany({ where: { productId } });
  await tx.productAlias.createMany({ data: [...keys.values()] });

  const units = new Map([[key(product.baseUnit), product.baseUnit]]);
  const packs = input.packs ?? product.packs;
  for (const pack of packs) {
    if (!pack?.unit || units.has(key(pack.unit)))
      throw new BadRequestException('Give every pack a different name.');
    units.set(key(pack.unit), pack.unit);
  }
  const rates = (input.rates ?? product.rates).map((rate) => {
    const unit = rate?.unit && units.get(key(rate.unit));
    if (!unit) throw new BadRequestException('Select an existing unit for each price.');
    return {
      unit,
      minimum: rate.minimum,
      pricePaise: rate.pricePaise,
      retailer: key(rate.retailer ?? ''),
    };
  });
  if (new Set(rates.map((r) => JSON.stringify([r.unit, r.minimum, r.retailer]))).size !== rates.length)
    throw new BadRequestException('Duplicate price thresholds for this unit and retailer.');
  if (input.packs !== undefined) {
    await tx.productPack.deleteMany({ where: { productId } });
    if (packs.length)
      await tx.productPack.createMany({
        data: packs.map(({ unit, factor }) => ({ productId, unit, factor })),
      });
  }
  if (input.rates !== undefined || input.packs !== undefined) {
    await tx.productRate.deleteMany({ where: { productId } });
    if (rates.length) await tx.productRate.createMany({ data: rates.map((r) => ({ ...r, productId })) });
  }
  const keep = input.photoIds ?? product.photos.map((p) => p.id);
  if (
    keep.length + images.length > 5 ||
    new Set(keep).size !== keep.length ||
    keep.some((id) => !product.photos.some((p) => p.id === id))
  )
    throw new BadRequestException('Select up to five photos belonging to this product.');
  if (input.photoIds !== undefined)
    await tx.productPhoto.deleteMany({ where: { productId, id: { notIn: keep } } });
  if (images.length)
    await tx.productPhoto.createMany({ data: images.map((image) => ({ ...image, productId })) });

  const saved = await tx.product.findUniqueOrThrow({
    where: { id: productId },
    include: details(actor),
  });
  const prices = ({ purchasePaise, sellingPaise, wholesalePaise, packs, rates }: Product) => ({
    purchasePaise,
    sellingPaise,
    wholesalePaise,
    packs: numericPacks(packs),
    rates,
  });
  if (!previous || JSON.stringify(prices(previous)) !== JSON.stringify(prices(saved))) {
    await tx.productPrice.create({ data: { productId, userId: actor.userId, snapshot: prices(saved) } });
  }
  await audit(tx, actor, previous ? 'PRODUCT_UPDATED' : 'PRODUCT_CREATED', productId);
  const { nameKey, ...response } = saved;
  return productResponse(response);
}

export class Quantity {
  @Text(24) unit!: string;
  @Whole(1) quantity!: number;
  @Optional() @Whole() overridePaise?: number;
}
export class Quote {
  @Optional() @IsIn(['WHOLESALE', 'SELLING']) mode: 'WHOLESALE' | 'SELLING' = 'WHOLESALE';
  @Optional() @Text(80, 0) retailer = '';
  @IsArray()
  @ArrayMinSize(1)
  @ArrayMaxSize(21)
  @ValidateNested({ each: true })
  @Type(() => Quantity)
  lines!: Quantity[];
}

// Prices are per selected pack. Every stock comparison uses the base unit.
export function priceSelection(
  product: Pick<
    Product,
    'baseUnit' | 'packs' | 'rates' | 'stock' | 'wholesalePaise' | 'sellingPaise' | 'active'
  >,
  input: Quote,
  actor: Actor,
) {
  if (!product.active) throw new BadRequestException('This product is archived.');
  const units = [{ unit: product.baseUnit, factor: 1 }, ...product.packs];
  const used = new Set<string>();
  let totalPaise = 0,
    baseQuantity = 0;
  const lines = input.lines.map((line) => {
    const pack = line?.unit && units.find((p) => key(p.unit) === key(line.unit));
    if (!pack || used.has(pack.unit))
      throw new BadRequestException('Select each available unit just once.');
    used.add(pack.unit);
    if (line.overridePaise !== undefined && !['OWNER', 'ADMIN'].includes(actor.role))
      throw new ForbiddenException('Only an owner or admin can change the rate.');
    baseQuantity = packUnits(pack.factor, line.quantity, baseQuantity);
    const rule =
      input.mode === 'SELLING'
        ? undefined
        : product.rates
            .filter(
              (r) =>
                r.unit === pack.unit &&
                r.minimum <= line.quantity &&
                (!r.retailer || r.retailer === key(input.retailer)),
            )
            .sort((a, b) => Number(!!b.retailer) - Number(!!a.retailer) || b.minimum - a.minimum)[0];
    const pricePaise =
      line.overridePaise ??
      rule?.pricePaise ??
      priceForUnits(input.mode === 'SELLING' ? product.sellingPaise : product.wholesalePaise, pack.factor);
    const amountPaise = pricePaise * line.quantity;
    totalPaise += amountPaise;
    if (!Number.isSafeInteger(totalPaise)) throw new BadRequestException('Amount too large.');
    const source =
      line.overridePaise !== undefined
        ? 'NEGOTIATED'
        : rule?.retailer
          ? 'RETAILER'
          : rule
            ? 'TIER'
            : input.mode;
    return {
      unit: pack.unit,
      factor: Number(pack.factor),
      quantity: line.quantity,
      pricePaise,
      amountPaise,
      source,
    };
  });
  return {
    lines,
    totalPaise,
    baseQuantity,
    stock: product.stock.toNumber(),
    remaining: product.stock.minus(baseQuantity).toNumber(),
  };
}
