# Windows setup for Yash Stores

Use PowerShell in the project folder. These steps are for local development with a USB phone. No paid hosting, Odoo changes or Docker setup is needed.

```powershell
Set-Location -LiteralPath 'C:\Users\YASH.SHAH\Downloads\yash Stores'
.\infrastructure\check.ps1
```

If PowerShell blocks the optional check script, continue with the commands below. Use `npm.cmd` on Windows to avoid an execution policy problem with npm.ps1.

## 1. Check what is already installed

| Tool | Result on this computer |
| --- | --- |
| Node.js and npm | 24.14.0 and 11.9.0, ready |
| Git, VS Code and Java | Git 2.56.0, VS Code, JDK 17, ready |
| PostgreSQL | Version 19 installed. The project finds the binaries even though psql is missing from PATH. |
| Docker | Desktop CLI installed, engine unavailable during checks. Optional. |
| Flutter and Dart | Flutter 3.50.4 and Dart 3.14.4 found in C:\src\flutter. The project scripts now find them automatically. |
| Android Studio and Android SDK | Android Studio 2026.2.3 and SDK platform tools installed. See step 4 to check the command-line tools and licenses. |

Disk space on C is limited. Use a USB phone for testing while space is tight. The configured Android emulator has a 10 GiB data partition. Check [Android Studio system requirements](https://developer.android.com/studio/install) before running the emulator.

## 2. Start your database and create the owner

The backend dependencies and first migration are already installed on this computer. Use this in a new PowerShell window when the server is stopped.

```powershell
Set-Location -LiteralPath 'C:\Users\YASH.SHAH\Downloads\yash Stores\backend'
npm.cmd run setup
npm.cmd run owner
npm.cmd start
```

The owner command asks for a username, display name and a password of 12 to 128 characters. Type it twice. Password input stays hidden. Choose it privately. There is no need to send it to anyone. If the owner exists, the command leaves it unchanged.

Open [http://127.0.0.1:3000/api/v1/health](http://127.0.0.1:3000/api/v1/health). Expect `{"status":"ok"}`. Keep the API window running during phone testing. If it already responds, use only `npm.cmd run owner` in the backend folder and skip starting another copy.

For later sessions, run `npm.cmd run dev` in the backend folder. Stop the API with Ctrl+C. To stop only the project database, then run `npm.cmd run db:stop`. To rerun integration tests, use `npm.cmd test`. Tests create and drop a randomly named local test database. They leave your shop records alone.

### Database details

- Local PostgreSQL listens only on 127.0.0.1 port 55439. The API uses port 3000. Your existing PostgreSQL services and Odoo are separate.
- Setup creates the local cluster in `.local/pgdata`, private credentials in `.local/database.json` and API configuration in `backend/.env`. Do not delete these to reset a password or share them. The generated config is for development only.
- On another computer install [Node 24](https://nodejs.org/en/download) and [PostgreSQL for Windows](https://www.postgresql.org/download/windows/), then run `npm.cmd ci` in backend before setup. For a custom PostgreSQL location set `$env:PG_BIN` to its bin folder first.
- For a separate, manually provisioned database, copy `backend/.env.example` to `backend/.env` on a clean checkout. Supply a private DATABASE_URL and a random JWT_SECRET of at least 32 bytes. Use `npm.cmd run db:migrate`, `npm.cmd run build`, `npm.cmd run owner` and `npm.cmd start`. Local setup, dev and test scripts are specifically for the project cluster.

## 3. Use the existing Flutter installation

This computer already has Flutter installed. The project commands in steps 5 and 6 work without a permanent PATH change. To use Flutter directly in a PowerShell window, run the following once in that window.

```powershell
$env:Path = "C:\src\flutter\bin;$env:LOCALAPPDATA\Android\Sdk\platform-tools;" + $env:Path
flutter --version
dart --version
```

For a permanent shortcut, add `C:\src\flutter\bin` and `%LOCALAPPDATA%\Android\Sdk\platform-tools` to the Windows **User Path** and reopen PowerShell. Leave your existing entries intact.

### Installing on another computer

1. Open the [official Windows Flutter download and installation guide](https://docs.flutter.dev/install/manual). Select Windows and get the stable SDK zip. The [Flutter SDK archive](https://docs.flutter.dev/install/archive) also lists stable downloads.
2. Extract it to `C:\Users\YASH.SHAH\develop\flutter`. Confirm `bin\flutter.bat` exists inside that folder. Avoid a nested flutter folder and avoid spaces in the SDK path.
3. Search Windows for **Edit environment variables for your account**. Under User variables select **Path → Edit → New**, add `C:\Users\YASH.SHAH\develop\flutter\bin`, and save.
4. Reopen PowerShell and VS Code. The VS Code Flutter extension is optional. You do not need another Dart download.

```powershell
flutter --version
dart --version
```

## 4. Check the Android SDK and licenses

1. Open the installed Android Studio. On another computer, first download [Android Studio for Windows](https://developer.android.com/studio) and run its setup wizard.
2. Open **More Actions → SDK Manager** on the welcome screen or **Tools → SDK Manager** inside a project. Platforms 35, 36 and 37 are already present on this computer.
3. Under **SDK Tools**, select **Android SDK Command-line Tools (latest)**, then **Apply**. Review prompts before continuing. The build tools, platform tools and NDK 28.2 are already installed. The emulator is optional with a USB phone. See [Flutter Android setup](https://docs.flutter.dev/platform-integration/android/setup).
4. Run the following in PowerShell and review the Android licenses. Accept only terms you agree to.

```powershell
& 'C:\src\flutter\bin\flutter.bat' doctor --android-licenses
& 'C:\src\flutter\bin\flutter.bat' doctor -v
```

Resolve any Flutter or Android toolchain errors. Windows desktop and browser development checks are outside this project. If the SDK is elsewhere, point Flutter and the phone script to it with `flutter config --android-sdk "YOUR_SDK_FOLDER"` and set the ANDROID_HOME user variable to that same folder.

## 5. Generate and verify the Android project

Use a second PowerShell window from the **project root**.

```powershell
Set-Location -LiteralPath 'C:\Users\YASH.SHAH\Downloads\yash Stores'
node infrastructure/android.mjs check
node infrastructure/android.mjs setup
```

The Android runner is already present under mobile/android. Setup keeps existing files and runs `flutter pub get`, `flutter analyze` and `flutter test`. The working Android application ID is `com.yashstores.yash_stores`. Confirm it before public release.

To build a debug APK without a connected phone, run `node infrastructure/android.mjs build` from the project root. The first build downloads Gradle dependencies. On success, the file is `mobile\build\app\outputs\flutter-apk\app-debug.apk`. This debug APK expects a USB connection and the local API for sign-in.

## 6. Run on your Android phone

1. On iQOO and vivo devices, open **Settings → About phone → Software information** and tap **Version** or **Software version** seven times. See the [vivo manual](https://in-exstatic-vivofs.vivo.com/gdHFRinHEMrj3yPG/1736324435975/fa46b9bfabcff339da339aa9b9be4e15.pdf#page=148). Search Settings for **Developer options** and turn on **USB debugging**. On other devices the seven taps may be on Build number.
2. Use a data-capable USB cable. Unlock your phone and allow USB debugging for your own PC when the prompt appears. Allowing file transfers alone does not enable debugging. Some phones need the [manufacturer's Windows USB driver](https://developer.android.com/studio/run/device).
3. Confirm the API is running in the first window. Run the commands below from the project root with one USB phone connected.

```powershell
& "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" devices
node infrastructure/android.mjs install
```

The phone should appear as `device`. An empty list means there is no debugging connection. For `unauthorized`, approve the prompt on the unlocked phone. The install command checks API health, sets up [USB port forwarding](https://developer.android.com/develop/ui/views/layout/webapps/access-local-server) and opens the existing debug APK without rebuilding. Review installation prompts on the phone. After reconnecting, restore the USB link with `& "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" -d reverse tcp:3000 tcp:3000`. For source changes, use `node infrastructure/android.mjs phone` to build and run through Flutter instead.

Sign in with the owner created in step 2. Follow the [phone acceptance checklist](user-guide.md). The local build relies on USB and a running PC. Independent access from other phones will require the hosted API later.

## Troubleshooting

- **Port 3000 in use** — check the health link before starting a second instance. Leave unrelated services alone.
- **Database startup error** — inspect `.local/postgres.log`, check port 55439 and check PG_BIN. Do not point the setup script at the Odoo data directory.
- **Device unauthorized** — unlock the phone and accept the USB debugging prompt. Reconnect the cable and run `flutter devices`.
- **Cannot reach the shop** — check API health and run the phone command again. On an emulator use `flutter run --dart-define=API_URL=http://10.0.2.2:3000/api/v1` in mobile instead.
- **Missing Flutter command** — check the exact path to flutter.bat, reopen the terminal, and run `Get-Command flutter`.
