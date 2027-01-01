import { BadRequestException } from '@nestjs/common';
import { ValidateBy } from 'class-validator';
import { Prisma } from './generated/prisma/client.js';

// A 0.001 kg step is one gram. Validate precision before PostgreSQL can round.
export function StockQuantity(min = 0) {
  return ValidateBy({
    name: 'stockQuantity',
    validator: {
      validate: (value: unknown) =>
        typeof value === 'number' && value >= min && value <= 2147483647 &&
        new Prisma.Decimal(value).decimalPlaces() <= 3,
      defaultMessage: () => `Enter at least ${min} with up to three decimal places.`,
    },
  });
}

type Units = Prisma.Decimal | number;

// Decimal math keeps 3 × 0.1 equal to 0.3 for the final stock check.
export function packUnits(factor: Units, count: number, previous = 0) {
  const units = new Prisma.Decimal(factor).times(count).plus(previous);
  if (units.gt(2147483647)) throw new BadRequestException('Quantity too large.');
  return units.toNumber();
}

export function priceForUnits(paise: number, units: Units) {
  const value = new Prisma.Decimal(units).times(paise).toDecimalPlaces(0, Prisma.Decimal.ROUND_HALF_UP);
  if (value.gt(Number.MAX_SAFE_INTEGER)) throw new BadRequestException('Amount too large.');
  return value.toNumber();
}

// Prisma serializes Decimal as a string. Preserve the numeric API contract for
// old whole-unit clients and for the numeric snapshots kept in sale records.
export function numericPacks(packs: { unit: string; factor: Prisma.Decimal }[]) {
  return packs.map(({ unit, factor }) => ({ unit, factor: factor.toNumber() }));
}

export function productResponse<T extends {
  stock: Prisma.Decimal;
  minStock: Prisma.Decimal;
  packs: { unit: string; factor: Prisma.Decimal }[];
}>(product: T) {
  return {
    ...product,
    stock: product.stock.toNumber(),
    minStock: product.minStock.toNumber(),
    packs: numericPacks(product.packs),
  };
}
