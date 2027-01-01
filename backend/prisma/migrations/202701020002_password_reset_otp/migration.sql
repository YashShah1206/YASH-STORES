BEGIN;
ALTER TABLE "users" ADD COLUMN IF NOT EXISTS "email" VARCHAR(120);
CREATE UNIQUE INDEX IF NOT EXISTS "users_email_key" ON "users"("email") WHERE "email" IS NOT NULL;

CREATE TABLE IF NOT EXISTS "password_reset_otps" (
  "id" UUID NOT NULL,
  "userId" UUID NOT NULL,
  "codeHash" TEXT NOT NULL,
  "attempts" INTEGER NOT NULL DEFAULT 0,
  "expiresAt" TIMESTAMPTZ(3) NOT NULL,
  "usedAt" TIMESTAMPTZ(3),
  "createdAt" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "password_reset_otps_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "password_reset_otps_userId_fkey"
    FOREIGN KEY ("userId") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE
);

CREATE INDEX IF NOT EXISTS "password_reset_otps_userId_createdAt_idx"
  ON "password_reset_otps"("userId", "createdAt");
COMMIT;
