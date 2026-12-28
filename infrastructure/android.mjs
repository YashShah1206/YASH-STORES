// Windows setup. Keep generated Android build files aligned with the installed Flutter SDK.
import { existsSync, cpSync, mkdirSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { resolve, join, delimiter } from 'node:path';
import { fileURLToPath } from 'node:url';
import { randomUUID } from 'node:crypto';
import { configureRunner } from './runner.mjs';

const root = fileURLToPath(new URL('../', import.meta.url));
const mobile = join(root, 'mobile');
const windows = process.platform === 'win32';
const sdk =
  process.env.ANDROID_HOME ||
  process.env.ANDROID_SDK_ROOT ||
  join(process.env.LOCALAPPDATA || '', 'Android', 'Sdk');
const adbPath = join(sdk, 'platform-tools', windows ? 'adb.exe' : 'adb');
const adb = existsSync(adbPath) ? adbPath : 'adb';

// Allow an extracted Windows SDK to work before the terminal picks up PATH changes.
// Prefer the user's selected Flutter installation and only affect this process.
if (windows) {
  const candidates = [
    process.env.FLUTTER_ROOT,
    'C:\\src\\flutter',
    join(process.env.USERPROFILE, 'develop', 'flutter'),
  ];
  const bins = candidates.filter(Boolean).map((folder) => join(folder, 'bin'))
    .filter((folder) => existsSync(join(folder, 'flutter.bat')));
  process.env.Path = [process.env.Path, ...bins, join(sdk, 'platform-tools')].join(delimiter);
}

function run(tool, args, cwd = mobile) {
  // Only fixed commands and a generated directory name are passed to flutter.bat.
  const batch = windows && tool === 'flutter';
  const result = batch
    ? spawnSync('cmd.exe', ['/d', '/c', 'flutter', ...args], {
        cwd,
        stdio: 'inherit',
        windowsHide: true,
      })
    : spawnSync(tool, args, { cwd, stdio: 'inherit', windowsHide: true });
  if (result.error || result.status !== 0) {
    throw new Error(tool + ' ' + args.join(' ') + ' failed. See documentation/windows-setup.md.');
  }
}

function generate() {
  if (existsSync(join(mobile, 'android'))) {
    console.log('Keeping the existing mobile/android directory.');
    return;
  }
  const local = resolve(root, '.local');
  mkdirSync(local, { recursive: true });
  const folder = 'runner_' + randomUUID().replaceAll('-', '');
  run(
    'flutter',
    [
      'create',
      '--no-pub',
      '--empty',
      '--platforms=android',
      '--org',
      'com.yashstores',
      '--project-name',
      'yash_stores',
      folder,
    ],
    local,
  );
  const source = join(local, folder);
  const android = join(source, 'android');
  configureRunner(android);
  cpSync(android, join(mobile, 'android'), { recursive: true, force: false, errorOnExist: true });
  if (existsSync(join(source, '.metadata')) && !existsSync(join(mobile, '.metadata'))) {
    cpSync(join(source, '.metadata'), join(mobile, '.metadata'));
  }
  console.log('Android runner created. Source files in mobile/lib were preserved.');
}

function usbDevice() {
  const result = spawnSync(adb, ['-d', 'get-state'], { encoding: 'utf8', windowsHide: true });
  if (result.error) throw new Error('Android platform tools unavailable. Check the SDK path.');
  if (result.status === 0 && result.stdout.trim() === 'device') return;
  if (/unauthorized/i.test(result.stderr)) {
    throw new Error('Unlock your phone and allow USB debugging for this computer.');
  }
  if (/more than one/i.test(result.stderr)) {
    throw new Error('Connect only the phone that should run Yash Stores.');
  }
  throw new Error('No USB debugging connection. Enable USB debugging on the phone, reconnect and approve this computer.');
}

async function runPhone(useApk = false) {
  const apk = join(mobile, 'build', 'app', 'outputs', 'flutter-apk', 'app-debug.apk');
  if (useApk && !existsSync(apk)) throw new Error('Run node infrastructure/android.mjs build first.');
  usbDevice();
  const response = await fetch('http://127.0.0.1:3000/api/v1/health', {
    signal: AbortSignal.timeout(5000),
  }).catch(() => null);
  if (!response?.ok || (await response.json()).status !== 'ok')
    throw new Error('Start the API on port 3000 first.');
  if (!existsSync(join(mobile, 'android')))
    throw new Error('Run node infrastructure/android.mjs setup first.');
  run(adb, ['-d', 'reverse', 'tcp:3000', 'tcp:3000']);
  if (useApk) {
    run(adb, ['-d', 'install', '-r', '-t', apk]);
    run(adb, ['-d', 'shell', 'am', 'start', '-W', '-n', 'com.yashstores.yash_stores/.MainActivity']);
    return;
  }
  run('flutter', ['run', '--debug', '--dart-define=API_URL=http://127.0.0.1:3000/api/v1']);
}

try {
  switch (process.argv[2] ?? 'check') {
    case 'check':
      console.log('Node', process.version);
      console.log('Android platform tools', existsSync(adbPath) ? adbPath : 'not found under ' + sdk);
      run('flutter', ['doctor', '-v']);
      break;
    case 'setup':
      run('flutter', ['--version']);
      generate();
      run('flutter', ['pub', 'get']);
      run('flutter', ['analyze']);
      run('flutter', ['test']);
      break;
    case 'build':
      generate();
      run('flutter', ['build', 'apk', '--debug']);
      break;
    case 'phone':
      await runPhone();
      break;
    case 'install':
      await runPhone(true);
      break;
    default:
      throw new Error('Use check, setup, build, install or phone.');
  }
} catch (error) {
  console.error(error.message);
  process.exitCode = 1;
}
