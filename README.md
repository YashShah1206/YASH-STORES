# Kamlesh Stores

A Flutter Android app for a family-run wholesale shop. The **0.4.1 development build** supports Gujarati, Hindi and English bills across print, PDF, images and text. The invoice screen can open WhatsApp with the customer's number and a prepared bill. The Android package name stays `com.yashstores.yash_stores` for in-place updates.

The phone build uses an existing hosted API supplied at compile time. The development default is a separate local API over USB. These environments have separate data. The original host and project folder still use the earlier name.

[Phone guide](documentation/user-guide.md) · [Windows setup](documentation/windows-setup.md) · [REST API](documentation/api-documentation.md) · [Data model](documentation/database-schema.md) · [Release checklist](documentation/deployment-guide.md) · [Requirements](documentation/requirements.md)

## Building for the existing phone service

From the mobile folder, use the following command with the same backend as the installed build.

```powershell
flutter.bat build apk --debug --target-platform android-arm64 --dart-define=API_URL=https://yash-stores.onrender.com/api/v1
```

Use the same signing key and install in place to preserve local preferences. An update to the APK does not deploy backend changes. The `202612300001_store_brand` database migration only renames the original shop default. Apply it separately through the backend deployment process. Keep custom payment account details unchanged.

## Running the local USB installation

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

## What to check

Use the [phone guide](documentation/user-guide.md) and test data. Saved bills affect inventory, payments and outstanding balances. Keep GST rates and the printed tax format under professional review. Production signing, offline behavior and hosted backup recovery require separate verification.

Use `flutter.bat test --no-pub --dart-define=SDK_HOME=C:\src\flutter tool/preview.dart` in mobile to render sample screens into `.local/preview`. These use fictional transactions.
