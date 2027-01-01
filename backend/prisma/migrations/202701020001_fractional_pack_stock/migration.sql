-- Keep every existing balance and movement in its original base unit.
BEGIN;
SET LOCAL lock_timeout = '10s';
ALTER TABLE products
  ALTER COLUMN stock TYPE numeric(13,3),
  ALTER COLUMN "minStock" TYPE numeric(13,3);
ALTER TABLE stock_movements ALTER COLUMN delta TYPE numeric(13,3);
ALTER TABLE product_packs
  DROP CONSTRAINT product_packs_factor_check,
  ALTER COLUMN factor TYPE numeric(13,3),
  ADD CONSTRAINT product_packs_factor_check CHECK (factor > 0 AND factor <= 2147483647);
COMMIT;
