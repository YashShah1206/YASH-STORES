-- Production performance & search indexes (idempotent, safe to re-run)
CREATE EXTENSION IF NOT EXISTS pg_trgm;

-- Fast case-insensitive product brand and name search
CREATE INDEX IF NOT EXISTS "products_brand_trgm_idx"
  ON "products" USING GIN (lower(COALESCE("brand", '')) gin_trgm_ops);

CREATE INDEX IF NOT EXISTS "products_namekey_trgm_idx"
  ON "products" USING GIN ("nameKey" gin_trgm_ops);

-- Fast stock filtering (low / out / available) and active catalog sorting
CREATE INDEX IF NOT EXISTS "products_active_stock_idx"
  ON "products" ("active", "stock");

-- Fast customer search across name, phone, code, and owner
CREATE INDEX IF NOT EXISTS "customers_name_trgm_idx"
  ON "customers" USING GIN (lower("name") gin_trgm_ops);

CREATE INDEX IF NOT EXISTS "customers_phone_idx"
  ON "customers" ("phone");

-- Fast Udhaar / outstanding invoice lookups & dashboard summary
CREATE INDEX IF NOT EXISTS "invoices_open_due_idx"
  ON "invoices" ("duePaise", "createdAt")
  WHERE "status" = 'POSTED' AND "duePaise" > 0;

-- Fast active session lookup during login/auth/refresh
CREATE INDEX IF NOT EXISTS "sessions_active_expires_idx"
  ON "sessions" ("userId", "expiresAt")
  WHERE "revokedAt" IS NULL;

-- Update planner statistics so PostgreSQL picks the new indexes immediately
ANALYZE "products";
ANALYZE "product_aliases";
ANALYZE "customers";
ANALYZE "invoices";
ANALYZE "sessions";
