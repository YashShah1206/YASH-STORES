# Yash Stores

An Android app for one family-run wholesale shop. This **0.3.0 development build** supports the catalogue and online billing. It uses the local Windows API and PostgreSQL database through USB. Use test data while the remaining business controls and production checks are in progress.

[Phone guide](documentation/user-guide.md) · [Windows setup](documentation/windows-setup.md) · [REST API](documentation/api-documentation.md) · [Data model](documentation/database-schema.md) · [Release checklist](documentation/deployment-guide.md) · [Requirements](documentation/requirements.md)

## Running the existing installation

Keep the PC on and the authorized Android phone connected. Check [API health](http://127.0.0.1:3000/api/v1/health). If the server has stopped, run the following from the project folder and keep the terminal open.

```powershell
Set-Location .\backend
npm.cmd run dev
```

After reconnecting USB, restore the link in PowerShell.

```powershell
& "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" -d reverse tcp:3000 tcp:3000
```

The owner is created once with `npm.cmd run owner`. Follow [Windows setup](documentation/windows-setup.md) for a new computer. Keep `.local` and `backend/.env` private, including backup files, credentials and shop photos.

## Code and verification

- **backend** uses NestJS, Prisma and PostgreSQL. Run `npm.cmd test` inside backend. The integration suite creates a separate temporary database and covers permissions, concurrency, pricing, payment retries and stock.
- **mobile** uses Flutter, Riverpod, GoRouter, Dio and secure token storage. Run `node infrastructure/android.mjs setup` from the project root for dependency checks, analysis and tests.
- **infrastructure** contains the Android helper. Use `node infrastructure/android.mjs build` to generate a debug APK and `node infrastructure/android.mjs install` to install it on one authorized USB device and launch the app.

## Milestones

| Phase | State |
| --- | --- |
| 1 | Implemented login, roles, device sessions, activity, products, categories and opening stock. |
| 2 | Implemented aliases, typed barcode lookup, private product photos, configurable packs, quantity breaks, retailer rates and price history. |
| 3 | Implemented online search and category billing, discounts, optional tax calculations, stock deductions, invoices, collections and balances. Verify physical printing and business rules before use. |
| 4 | Customer records and invoice balances are available. Full ledgers, credit limits, suppliers, purchases, returns and expenses remain. |
| 5 | Home shows current stock, today's sales and customer dues. Reports, profit and exports remain. |
| 6 | Planned camera recognition, barcode scanning and voice suggestions. |
| 7 | Planned offline billing, sync and notifications. The current retry feature only recovers a submitted sale. |
| 8 | Planned cloud hosting, encrypted transport, backup restore testing, security and performance checks and production signing. |

Saving a bill immediately posts inventory and payment changes. There is no cancellation or return workflow yet. GST calculations and the printed format require professional verification before use.
