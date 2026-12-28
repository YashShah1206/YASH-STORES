BEGIN;

CREATE TABLE notification_preferences (
  "userId" UUID PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
  "lowStock" BOOLEAN NOT NULL DEFAULT TRUE,
  "outOfStock" BOOLEAN NOT NULL DEFAULT TRUE,
  "customerReminders" BOOLEAN NOT NULL DEFAULT TRUE,
  "supplierReminders" BOOLEAN NOT NULL DEFAULT TRUE,
  "syncFailures" BOOLEAN NOT NULL DEFAULT TRUE,
  "dailySummary" BOOLEAN NOT NULL DEFAULT TRUE,
  "updatedAt" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE sync_logs (
  id UUID PRIMARY KEY,
  "userId" UUID NOT NULL REFERENCES users(id),
  "sessionId" UUID NOT NULL REFERENCES sessions(id),
  device VARCHAR(80) NOT NULL,
  "invoiceId" UUID NOT NULL,
  status VARCHAR(20) NOT NULL CHECK (status IN ('SYNCED', 'DUPLICATE', 'CONFLICT', 'ERROR')),
  message VARCHAR(250),
  "createdAt" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX "sync_logs_userId_createdAt_idx" ON sync_logs("userId", "createdAt");
CREATE INDEX "sync_logs_createdAt_idx" ON sync_logs("createdAt");

COMMIT;
