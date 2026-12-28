import { existsSync, readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { join } from 'node:path';

export function configureRunner(android) {
  const src = join(android, 'app', 'src');
  const manifestPath = join(src, 'main', 'AndroidManifest.xml');
  const original = readFileSync(manifestPath, 'utf8');
  if (!original.includes('<application') || !original.includes('android:label=')) {
    throw new Error('Unexpected Android template. Review its manifest first.');
  }
  let manifest = original.replace(/android:label="[^"]*"/, 'android:label="Yash Stores"');
  if (!manifest.includes('android.permission.INTERNET')) {
    manifest = manifest.replace(
      '<application',
      '<uses-permission android:name="android.permission.INTERNET" />\n    <application',
    );
  }
  manifest = manifest
    .replace(/\s+android:allowBackup="[^"]*"/, '')
    .replace(/\s+android:usesCleartextTraffic="[^"]*"/, '')
    .replace('<application', '<application android:allowBackup="false" android:usesCleartextTraffic="false"');
  writeFileSync(manifestPath, manifest);

  const xml = join(src, 'debug', 'res', 'xml');
  mkdirSync(xml, { recursive: true });
  const debugPath = join(src, 'debug', 'AndroidManifest.xml');
  const debug = existsSync(debugPath)
    ? readFileSync(debugPath, 'utf8')
    : '<manifest xmlns:android="http://schemas.android.com/apk/res/android"></manifest>';
  if (!debug.includes('</manifest>') || debug.includes('<application')) {
    throw new Error('Review the debug manifest before adding a local network exception.');
  }
  writeFileSync(debugPath, debug.replace('</manifest>',
    '    <application android:networkSecurityConfig="@xml/debug_network" />\n</manifest>'));
  writeFileSync(
    join(xml, 'debug_network.xml'),
    `<network-security-config>
    <base-config cleartextTrafficPermitted="false" />
    <domain-config cleartextTrafficPermitted="true">
        <domain>127.0.0.1</domain>
        <domain>10.0.2.2</domain>
    </domain-config>
</network-security-config>
`,
  );
}
