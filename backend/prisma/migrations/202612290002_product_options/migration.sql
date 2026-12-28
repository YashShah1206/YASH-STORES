BEGIN;
CREATE EXTENSION IF NOT EXISTS pg_trgm;
ALTER TABLE "products" ADD COLUMN "barcode" VARCHAR(80) UNIQUE;

-- One namespace shared by names, codes and informal names. No race between phones.
CREATE TABLE "product_aliases" (
  "key" TEXT PRIMARY KEY CHECK (length("key") > 0),
  "label" VARCHAR(120) NOT NULL,
  "kind" TEXT NOT NULL CHECK ("kind" IN ('NAME','SKU','BARCODE','ALIAS')),
  "productId" UUID NOT NULL REFERENCES products(id) ON UPDATE CASCADE
);
CREATE INDEX "product_aliases_productId_idx" ON product_aliases("productId");
CREATE INDEX "alias_lookup" ON product_aliases USING GIN ("key" gin_trgm_ops);
INSERT INTO product_aliases SELECT "nameKey", name, 'NAME', id FROM products;
INSERT INTO product_aliases SELECT lower(sku), sku, 'SKU', id FROM products WHERE lower(sku) <> "nameKey";

CREATE TABLE "product_packs" (
  "productId" UUID NOT NULL REFERENCES products(id) ON UPDATE CASCADE,
  unit VARCHAR(24) NOT NULL,
  factor INTEGER NOT NULL CHECK (factor > 1),
  PRIMARY KEY ("productId",unit)
);
CREATE TABLE "product_rates" (
  "productId" UUID NOT NULL REFERENCES products(id) ON UPDATE CASCADE,
  unit VARCHAR(24) NOT NULL,
  retailer VARCHAR(80) NOT NULL DEFAULT '',
  minimum INTEGER NOT NULL CHECK (minimum > 0),
  "pricePaise" INTEGER NOT NULL CHECK ("pricePaise" >= 0),
  PRIMARY KEY ("productId", unit, retailer, minimum)
);
CREATE TABLE "product_images" (
  id UUID PRIMARY KEY,
  "productId" UUID NOT NULL REFERENCES products(id) ON UPDATE CASCADE,
  data BYTEA NOT NULL, thumb TEXT NOT NULL,
  "createdAt" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX "product_images_productId_idx" ON product_images("productId");
CREATE TABLE price_history (
  id UUID PRIMARY KEY,
  "productId" UUID NOT NULL REFERENCES products(id) ON UPDATE CASCADE,
  snapshot JSONB NOT NULL,
  "userId" UUID REFERENCES users(id),
  "createdAt" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX "price_history_productId_createdAt_idx" ON price_history("productId","createdAt");
INSERT INTO price_history(id,"productId",snapshot)
SELECT gen_random_uuid(), id, jsonb_build_object('purchasePaise',"purchasePaise",'sellingPaise',"sellingPaise",
 'wholesalePaise',"wholesalePaise",'packs','[]'::jsonb,'rates','[]'::jsonb) FROM products;
COMMIT;
