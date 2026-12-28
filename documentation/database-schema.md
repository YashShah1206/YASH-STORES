# Yash Stores data model

## Phase 1 decisions

One installation serves one shop. Each family member has their own user and sessions. Each device talks to the same API. There is no shop selector or public signup. A second, unrelated shop would require separate hosting or explicit tenant keys and isolation tests.

| Record | Rules |
| --- | --- |
| users | UUID, unique canonical login, display name, password hash, role, enabled flag and timestamps. One owner, created locally. Disable accounts to retain history. |
| sessions | One row per login. References a user. Stores device label, digest of the current refresh JWT, expiration, last use and revocation. No raw tokens. |
| categories | A root or one child level. The optional parent is another category. Names are unique among siblings ignoring case and extra spaces. No reparenting or deletion in this phase. |
| products | Stable UUID and unique normalized name and SKU. Optional brand, description, category. A child category identifies its parent. Whole base units, minimum stock, opening quantity and three prices in integer INR paise per base unit. Product status supports archiving. |
| stock_movements | Append a positive opening entry in the product creation transaction if stock is nonzero. Every entry carries a product, signed base quantity, reason, reference, user, session and time. Current stock is a cached balance, never a field in an edit request. |
| audit_events | Entity ID, action, actor, optional session and timestamp. Written with the business change. No passwords or tokens in events. |

Requests with an old version of a product, category or user must fail with HTTP 409. The app reloads before retrying. The database enforces nonnegative prices and balances. A base unit cannot be changed after creation. Keep quantities within signed 32-bit bounds in this first phase. All timestamps are stored with time zone.

## Catalogue extension

The product_aliases table indexes the normalized master name, SKU, optional barcode and alternate names in one unique namespace. A conflicting name rolls back the product, its packaging, rates and opening movement. Product photos are private re-encoded JPEGs in the local database for development. Product packs use factors relative to the base unit. Product rates key on unit, optional retailer code and quantity threshold. Price history stores snapshots with the responsible user. Product edits are versioned. The quote endpoint calculates a price and stock preview only.

## Online billing design

A bill uses a UUID from the client and a separate sequential display number. The request fingerprint and actor must match on retry. Each bill holds the price, quantity, unit, SKU, tax and customer snapshots used when posted. Line cost snapshots remain server-side. A payment references exactly one invoice. A named customer is required when credit remains. Customer outstanding is the sum of unpaid invoices. Sales and receipts provide the debit and credit records. A unique payment ID protects a repeated collection request.

All product quantities in a bill are combined by master product. The server rechecks the product version, derives prices from the database and applies reductions in stable product order with conditional stock updates. The invoice, payment, inventory movements and audit event must commit together. Concurrent shortages must fail cleanly.

## Planned extensions in order

- Phase 4 adds customers, suppliers, purchase lines, payment allocations, debit and credit entries, returns and expenses. Introduce the minimum customer and ledger references needed for credit invoices alongside billing. Post the ledger and payments atomically. Use compensating entries for corrections.
- Phase 5 builds report queries from posted records. Define the shop time zone, cost method, return handling and rounding before reporting profit. Verify tax configuration with the shop's qualified professional before enabling GST invoicing.
- Phases 6 and 7 add confirmed camera and voice matches and a local SQLite outbox. Retain pending bills until the API acknowledges their ID. Show a conflict on shortages and preserve unsent work. Test retries, restarts and multi-device sales.
- Phase 8 covers Railway, encrypted transport, separate environments, backup restoration, load testing, permissions review and Android signing. No production data should be used in the local cluster.
