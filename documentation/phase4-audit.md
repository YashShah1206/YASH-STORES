# Phase 4 – Production Hardening, Audit & Deployment Report

## 1. Completed Modules
- **Phase 1**: NestJS + Prisma 7 + PostgreSQL foundation, Swagger (`/api/docs`, `/api/docs-json`), HTTP request logging, health check (`/api/v1/health`), JWT auth + refresh rotation, RBAC (`OWNER`, `ADMIN`, `BILLING`, `VIEWER`), user/device/session management, audit events, dynamic categories, product CRUD, aliases + `pg_trgm` fuzzy suggestions, barcodes, images (`sharp`), packaging conversions, price tiers, price history, opening stock.
- **Phase 2**: Smart billing/POS, customer CRUD/credit limit/opening balance/ledger/payments, supplier CRUD/opening balance/ledger/payments, purchases & purchase returns, invoice search/cancellation/sales returns, damaged & manual stock adjustments, optional GST (CGST/SGST/IGST, HSN, inclusive/exclusive), expenses with receipt attachment.
- **Phase 3**: Business dashboard with date filters (`today`, `yesterday`, `week`, `month`, `year`, `custom`) and documented gross vs. net profit calculations, 14 report types with RBAC, real CSV (Excel-ready UTF-8 BOM) & PDF 1.4 exports, notifications & per-user preferences, multi-device sync log/history, voice billing parser (`POST /smart/voice-parse`), local grayscale image matching (`POST /smart/match-image`).
- **Phase 4**: CORS allowlist configuration (`CORS_ORIGINS`), automated PostgreSQL backup & restore verification (`backend/scripts/backup.mjs`), Railway deployment config (`backend/railway.json`), production env template (`backend/.env.production.example`).

## 2. Backend Security Audit
- **Password hashing**: Node `scrypt` with independent salts (`N=32768, r=8, p=3`).
- **JWT security**: 15-min HS256 access tokens, single-use refresh token rotation stored as SHA-256 hashes, `JWT_SECRET` >= 32 bytes enforced at startup.
- **Authorization**: Global `AccessGuard` + `@Roles(...)` decorator; privileged financial data (`purchasePaise`, `grossProfitPaise`, `netProfitPaise`, `inventoryValuePaise`, `supplierOutstandingPaise`) hidden from `BILLING` and `VIEWER`.
- **Validation & SQL injection**: Global `ValidationPipe` (`whitelist`, `forbidNonWhitelisted`, `forbidUnknownValues`), parameterized Prisma queries and tagged `$queryRaw` templates only.
- **Headers, Rate Limiting, CORS**: `helmet` security headers, `@nestjs/throttler` (180/min global, 10/min on login), optional `CORS_ORIGINS` allowlist.
- **Uploads**: `sharp` re-encoding with 1 MB and pixel limits; JPEG output only.

## 3. Database Reliability & Backup Confirmation
- Foreign keys, unique constraints, optimistic locking `version` fields, and `CHECK` constraints verified across 5 migrations.
- Atomic stock updates use conditional `updateMany({ where: { stock: { gte: units } } })` inside PostgreSQL transactions to prevent concurrent overselling across devices.
- Backup script verified: `pg_dump` custom-format archive created and restored cleanly into a temporary verification database (**15 tables restored**).

## 4. Known Limitations (Honest Status before Cloud Production)
- **Live Railway Deployment**: `backend/railway.json` and `backend/.env.production.example` are ready; live deployment requires the owner's Railway account, domain, and production `DATABASE_URL`/`JWT_SECRET`.
- **Android Release Signing**: A production keystore (`.jks`) and `key.properties` must be created and stored securely by the owner to build signed release APK/AAB files with `--dart-define=API_URL=https://<domain>/api/v1`.
- **Offline SQLite Outbox**: Current mobile retry safely preserves and retries a pending submitted invoice (`pending_sale_<userId>` in secure storage). Full Drift/SQLite local product catalog cache and multi-invoice offline outbox, plus native camera barcode scanning (`mobile_scanner`) and live microphone plugin (`speech_to_text`), are ready to be added as native Flutter packages when network/pub.dev builds are run.
- **GST Verification**: Confirm HSN codes, GST rates, and printed invoice format with a qualified tax professional before issuing live tax invoices.

## 5. Run & Deploy Instructions
- **Local backend**: `Set-Location backend; npm.cmd run dev` (health: `http://127.0.0.1:3000/api/v1/health`, Swagger: `http://127.0.0.1:3000/api/docs`).
- **Backup & verify**: `npm.cmd run db:backup` and `node scripts/backup.mjs verify <path-to-dump>`.
- **Railway deploy**: Connect `backend/` directory to Railway, attach PostgreSQL, configure variables from `backend/.env.production.example`, and deploy.
