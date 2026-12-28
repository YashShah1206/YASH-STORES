# Phase 1 REST API

Development base URL is `http://127.0.0.1:3000/api/v1`. Interactive Swagger UI is available at `http://127.0.0.1:3000/api/docs` (OpenAPI JSON at `/api/docs-json`). Send JSON with Content-Type application/json. Use `Authorization: Bearer <accessToken>` except for health, login and refresh. No database credentials belong on a phone. IDs are UUIDs. Dates are timestamps with offsets. Money is in integer paise and stock is in whole base units.

## Identity

| Method and route | Body or result | Permission |
| --- | --- | --- |
| GET /health | 200 with status ok or 503 if the database cannot be queried | Public |
| POST /auth/login | username, password, device. Returns user, sessionId, accessToken and refreshToken | Public, 10 requests per minute per IP |
| POST /auth/refresh | refreshToken. Returns a new pair plus user and sessionId. Replace the previous token immediately. | Current refresh token |
| GET /auth/me | Current account with id, username, displayName, role, active and version | Signed in |
| GET /auth/sessions | Your active device labels, session IDs and timestamps | Signed in |
| DELETE /auth/sessions/{id} | Revoke one of your sessions. Returns 204. | Session owner |
| POST /auth/logout | Revoke the current session. Returns 204. | Signed in |
| GET /users | List accounts, excluding password hashes | OWNER |
| POST /users | username, displayName, password and role | OWNER |
| PATCH /users/{id} | version and one or more of displayName, password, role, active | OWNER |
| GET /users/activity | Latest 100 events with username and device when available | OWNER |

Owner creation is available through `npm.cmd run owner` only. A username is 3–40 letters from A to Z, digits, dot, underscore or hyphen. Matching ignores case. Display names and device labels allow 1–80 characters. Set passwords of 12–128 characters. Roles assignable to staff are ADMIN, BILLING and VIEWER. The owner cannot be disabled or demoted. Role assignment, disabling or a password reset revokes the target's sessions.

Access JWTs last 15 minutes. A refresh JWT is valid once within the 30-day session. Send only one refresh request at a time per phone. A successful refresh preserves the original session expiry. The API checks the session, enabled flag and current role on every private request. The password hash uses Node scrypt with independent salts and parameters N=32768, r=8 and p=3 as listed by [OWASP](https://cheatsheetseries.owasp.org/cheatsheets/Password_Storage_Cheat_Sheet.html).

## Catalogue

| Method and route | Inputs | Permission |
| --- | --- | --- |
| GET /categories | List roots and subcategories. A null parentId marks a root. | All signed-in users |
| POST /categories | name up to 80 characters, optional parentId of a root | OWNER, ADMIN |
| PATCH /categories/{id} | name, version | OWNER, ADMIN |
| GET /products | Optional q, status, categoryId, offset and limit | All signed-in users |
| GET /products/{id} | Get a single product | All signed-in users |
| POST /products | Product fields plus baseUnit and optional openingStock | OWNER, ADMIN |
| PUT /products/{id} | Replace editable fields. Send active and version. Omit baseUnit and openingStock. | OWNER, ADMIN |
| GET /products/{id}/movements | Latest 100 stock movements | OWNER, ADMIN |

Product list status defaults to `active`. Other options are `archived` and `all`. Search matches partial names, SKUs or brands. A root category filter includes its children. Page size defaults to 50 and may be 1 to 100. Zero-based offset defaults to 0. A list returns `{total, items, offset, limit}`. BILLING and VIEWER responses omit purchasePaise. Archived products retain their identifiers and history.

Example POST body for test data only. There are no seeded products.

```json
{
  "name": "Sample pack 100 g",
  "sku": "QA-100",
  "brand": "Sample",
  "description": "Use for local testing",
  "categoryId": null,
  "baseUnit": "packet",
  "openingStock": 25,
  "minStock": 5,
  "purchasePaise": 900,
  "sellingPaise": 1200,
  "wholesalePaise": 1050
}
```

Names are required up to 120 characters. SKU accepts up to 40 ASCII letters, numbers, dot, underscore, slash and hyphen. Base unit is a required label of up to 24 characters. Brand, description and categoryId are optional. A PUT clears omitted optional fields. Prices and minimum stock are required, with bounds 0 to 2147483647. Products start active at version 1. The API rejects direct writes to stock. Positive opening stock creates a movement with reason OPENING and a reference to the product.

## Response handling

- GET, PATCH, PUT, login and refresh return 200 on success. Other creations return 201. Logout and session deletion have no body.
- 400 indicates invalid data, an unknown field or invalid parent. 401 means the credentials or session are invalid. 403 indicates insufficient permission.
- 404 indicates a missing record. 409 indicates a duplicate identifier or an out-of-date edit. Reload the record before retrying and preserve any unsaved entry for comparison.
- 429 means the endpoint rate limit was reached. Wait and retry. The general limit is 180 requests per endpoint per minute per IP in this local implementation.
- Validation errors supply a message string or array. Never log authorization headers, passwords or tokens. A lost response after a write requires checking the record before retrying.
