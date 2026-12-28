BEGIN;

ALTER TABLE customers
  ADD COLUMN "ownerName" VARCHAR(80),
  ADD COLUMN "creditLimitPaise" INTEGER NOT NULL DEFAULT 0 CHECK ("creditLimitPaise" >= 0),
  ADD COLUMN "openingBalancePaise" INTEGER NOT NULL DEFAULT 0 CHECK ("openingBalancePaise" >= 0),
  ADD COLUMN version INTEGER NOT NULL DEFAULT 1,
  ADD COLUMN "updatedAt" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP;

ALTER TABLE invoices
  ADD COLUMN status TEXT NOT NULL DEFAULT 'POSTED' CHECK (status IN ('POSTED', 'CANCELLED')),
  ADD COLUMN "cancelledAt" TIMESTAMPTZ(3),
  ADD COLUMN "cancelReason" VARCHAR(250);

CREATE TABLE sales_returns (
  id UUID PRIMARY KEY,
  "invoiceId" UUID NOT NULL REFERENCES invoices(id) ON UPDATE CASCADE,
  "userId" UUID NOT NULL REFERENCES users(id),
  "sessionId" UUID NOT NULL REFERENCES sessions(id),
  "totalPaise" INTEGER NOT NULL CHECK ("totalPaise" > 0),
  reason VARCHAR(250) NOT NULL,
  details JSONB NOT NULL,
  "createdAt" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX "sales_returns_invoiceId_idx" ON sales_returns("invoiceId");

CREATE TABLE suppliers (
  id UUID PRIMARY KEY,
  name VARCHAR(120) NOT NULL,
  code VARCHAR(80) NOT NULL UNIQUE,
  "contactName" VARCHAR(80),
  phone VARCHAR(20),
  gstin VARCHAR(15),
  address VARCHAR(250),
  "openingBalancePaise" INTEGER NOT NULL DEFAULT 0 CHECK ("openingBalancePaise" >= 0),
  version INTEGER NOT NULL DEFAULT 1,
  "createdAt" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updatedAt" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE purchases (
  id UUID PRIMARY KEY,
  number SERIAL UNIQUE NOT NULL,
  "supplierInvoice" VARCHAR(60),
  "supplierId" UUID NOT NULL REFERENCES suppliers(id) ON DELETE RESTRICT ON UPDATE CASCADE,
  "userId" UUID NOT NULL REFERENCES users(id),
  "sessionId" UUID NOT NULL REFERENCES sessions(id),
  "totalPaise" INTEGER NOT NULL CHECK ("totalPaise" > 0),
  "duePaise" INTEGER NOT NULL CHECK ("duePaise" BETWEEN 0 AND "totalPaise"),
  details JSONB NOT NULL,
  "createdAt" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX "purchases_createdAt_idx" ON purchases("createdAt");
CREATE INDEX "purchases_supplierId_createdAt_idx" ON purchases("supplierId", "createdAt");

CREATE TABLE supplier_payments (
  id UUID PRIMARY KEY,
  "supplierId" UUID NOT NULL REFERENCES suppliers(id) ON UPDATE CASCADE,
  "purchaseId" UUID REFERENCES purchases(id) ON UPDATE CASCADE,
  "userId" UUID NOT NULL REFERENCES users(id),
  "sessionId" UUID NOT NULL REFERENCES sessions(id),
  "amountPaise" INTEGER NOT NULL CHECK ("amountPaise" > 0),
  method TEXT NOT NULL CHECK (method IN ('CASH', 'UPI', 'BANK')),
  notes VARCHAR(200),
  "createdAt" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX "supplier_payments_supplierId_createdAt_idx" ON supplier_payments("supplierId", "createdAt");
CREATE INDEX "supplier_payments_purchaseId_idx" ON supplier_payments("purchaseId");

CREATE TABLE purchase_returns (
  id UUID PRIMARY KEY,
  "purchaseId" UUID NOT NULL REFERENCES purchases(id) ON UPDATE CASCADE,
  "userId" UUID NOT NULL REFERENCES users(id),
  "sessionId" UUID NOT NULL REFERENCES sessions(id),
  "totalPaise" INTEGER NOT NULL CHECK ("totalPaise" > 0),
  reason VARCHAR(250) NOT NULL,
  details JSONB NOT NULL,
  "createdAt" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX "purchase_returns_purchaseId_idx" ON purchase_returns("purchaseId");

CREATE TABLE ledger_entries (
  id UUID PRIMARY KEY,
  "partyType" TEXT NOT NULL CHECK ("partyType" IN ('CUSTOMER', 'SUPPLIER')),
  "customerId" UUID REFERENCES customers(id) ON UPDATE CASCADE,
  "supplierId" UUID REFERENCES suppliers(id) ON UPDATE CASCADE,
  "entryType" TEXT NOT NULL,
  "referenceId" UUID NOT NULL,
  "debitPaise" INTEGER NOT NULL DEFAULT 0 CHECK ("debitPaise" >= 0),
  "creditPaise" INTEGER NOT NULL DEFAULT 0 CHECK ("creditPaise" >= 0),
  note VARCHAR(250),
  "userId" UUID NOT NULL REFERENCES users(id),
  "sessionId" UUID NOT NULL REFERENCES sessions(id),
  "createdAt" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX "ledger_entries_customerId_createdAt_idx" ON ledger_entries("customerId", "createdAt");
CREATE INDEX "ledger_entries_supplierId_createdAt_idx" ON ledger_entries("supplierId", "createdAt");

CREATE TABLE expenses (
  id UUID PRIMARY KEY,
  category TEXT NOT NULL CHECK (category IN ('TRANSPORT', 'DELIVERY', 'STAFF', 'ELECTRICITY', 'MAINTENANCE', 'OTHER')),
  "amountPaise" INTEGER NOT NULL CHECK ("amountPaise" > 0),
  "expenseDate" TIMESTAMPTZ(3) NOT NULL,
  method TEXT NOT NULL CHECK (method IN ('CASH', 'UPI', 'BANK')),
  description VARCHAR(250) NOT NULL,
  "receiptData" BYTEA,
  "userId" UUID NOT NULL REFERENCES users(id),
  "sessionId" UUID NOT NULL REFERENCES sessions(id),
  "createdAt" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX "expenses_expenseDate_idx" ON expenses("expenseDate");
CREATE INDEX "expenses_category_expenseDate_idx" ON expenses(category, "expenseDate");

COMMIT;
