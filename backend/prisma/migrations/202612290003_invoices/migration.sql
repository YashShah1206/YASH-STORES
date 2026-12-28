BEGIN;
ALTER TABLE products ADD COLUMN hsn VARCHAR(8), ADD COLUMN "gstBps" INTEGER CHECK ("gstBps" BETWEEN 0 AND 10000),
ADD COLUMN inclusive BOOLEAN NOT NULL DEFAULT FALSE;
CREATE TABLE customers (
 id UUID PRIMARY KEY, name VARCHAR(120) NOT NULL, code VARCHAR(80) NOT NULL UNIQUE,
 phone VARCHAR(20), gstin VARCHAR(15), address VARCHAR(250), "createdAt" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE TABLE invoices (
 id UUID PRIMARY KEY, number SERIAL UNIQUE NOT NULL, "requestHash" TEXT NOT NULL,
 "userId" UUID NOT NULL REFERENCES users(id), "sessionId" UUID NOT NULL REFERENCES sessions(id),
 "customerId" UUID REFERENCES customers(id) ON DELETE RESTRICT ON UPDATE CASCADE,
 "totalPaise" INTEGER NOT NULL CHECK ("totalPaise">0),
 "duePaise" INTEGER NOT NULL CHECK ("duePaise" BETWEEN 0 AND "totalPaise"),
 details JSONB NOT NULL, costs JSONB NOT NULL,
 "createdAt" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
 CHECK ("duePaise"=0 OR "customerId" IS NOT NULL)
);
CREATE INDEX "invoices_createdAt_idx" ON invoices("createdAt");
CREATE INDEX "invoices_customerId_createdAt_idx" ON invoices("customerId","createdAt");
CREATE TABLE receipts (
 id UUID PRIMARY KEY, "invoiceId" UUID NOT NULL REFERENCES invoices(id) ON UPDATE CASCADE,
 "userId" UUID NOT NULL REFERENCES users(id), "sessionId" UUID NOT NULL REFERENCES sessions(id),
 "amountPaise" INTEGER NOT NULL CHECK ("amountPaise">0), method TEXT NOT NULL CHECK(method IN ('CASH','UPI','BANK')),
 "createdAt" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX "receipts_invoiceId_idx" ON receipts("invoiceId");
COMMIT;
