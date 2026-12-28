BEGIN;

ALTER TABLE invoices
  ADD COLUMN "dueDate" TIMESTAMPTZ(3);

ALTER TABLE receipts
  ADD COLUMN reference VARCHAR(80),
  ADD COLUMN notes VARCHAR(200);

CREATE TABLE business_settings (
  id INTEGER PRIMARY KEY CHECK (id = 1),
  "shopName" VARCHAR(120) NOT NULL DEFAULT 'Yash Stores',
  address VARCHAR(250),
  phone VARCHAR(20),
  email VARCHAR(120),
  website VARCHAR(120),
  gstin VARCHAR(15),
  "defaultTermsDays" INTEGER NOT NULL DEFAULT 15 CHECK ("defaultTermsDays" >= 0),
  "invoiceTemplate" VARCHAR(20) NOT NULL DEFAULT 'CLASSIC' CHECK ("invoiceTemplate" IN ('CLASSIC', 'MODERN', 'MINIMAL')),
  "updatedAt" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP
);

INSERT INTO business_settings (id, "shopName", "defaultTermsDays", "invoiceTemplate")
VALUES (1, 'Yash Stores', 15, 'CLASSIC')
ON CONFLICT (id) DO NOTHING;

COMMIT;
