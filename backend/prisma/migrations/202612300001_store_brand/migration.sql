BEGIN;
ALTER TABLE business_settings ALTER COLUMN "shopName" SET DEFAULT 'Kamlesh Stores';
UPDATE business_settings SET "shopName" = 'Kamlesh Stores', "updatedAt" = CURRENT_TIMESTAMP
WHERE id = 1 AND "shopName" = 'Yash Stores';
COMMIT;
