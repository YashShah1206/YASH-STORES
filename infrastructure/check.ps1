$ErrorActionPreference = 'Stop'
Write-Output 'Yash Stores - Windows development checks'
$androidSdk = if ($env:ANDROID_HOME) { $env:ANDROID_HOME } elseif ($env:ANDROID_SDK_ROOT) { $env:ANDROID_SDK_ROOT } else { "$env:LOCALAPPDATA\Android\Sdk" }
$flutterBin = @($env:FLUTTER_ROOT,'C:\src\flutter',"$env:USERPROFILE\develop\flutter") | Where-Object { $_ -and (Test-Path -LiteralPath "$_\bin\flutter.bat") } | Select-Object -First 1
foreach ($name in 'node.exe','npm.cmd','git.exe','java.exe','code.cmd','flutter.bat','dart.bat','adb.exe') {
    $tool = Get-Command $name -ErrorAction SilentlyContinue
    if ($tool) { Write-Output ("Found {0} at {1}" -f $name, $tool.Source) }
    elseif ($name -in 'flutter.bat','dart.bat' -and $flutterBin) { Write-Output "Found $name in $flutterBin\bin (outside PATH)" }
    elseif ($name -eq 'adb.exe' -and (Test-Path -LiteralPath "$androidSdk\platform-tools\adb.exe")) { Write-Output "Found adb in $androidSdk\platform-tools (outside PATH)" }
    else { Write-Output ("Missing from PATH: {0}" -f $name) }
}
$pg = Get-ChildItem -Path "$env:ProgramFiles\PostgreSQL\*\bin\pg_ctl.exe" -ErrorAction SilentlyContinue
if ($pg) { $pg | ForEach-Object { Write-Output "PostgreSQL tools found at $($_.FullName)" } }
else { Write-Output 'Check PostgreSQL binaries or set PG_BIN manually.' }
Write-Output ("Android Studio in default location: " + (Test-Path -LiteralPath "$env:ProgramFiles\Android\Android Studio\bin\studio64.exe"))
Write-Output ("Android command-line tools found: " + [bool](Get-Item -Path "$androidSdk\cmdline-tools\*\bin\sdkmanager.bat" -ErrorAction SilentlyContinue))
Write-Output ("Android SDK platform tools found: " + (Test-Path -LiteralPath "$androidSdk\platform-tools\adb.exe"))
Write-Output ("Free space on C: {0:N1} GiB" -f ([System.IO.DriveInfo]::new('C:\').AvailableFreeSpace / 1GB))
try {
    $health = Invoke-RestMethod -Uri 'http://127.0.0.1:3000/api/v1/health' -TimeoutSec 4
    Write-Output "Local API health: $($health.status)"
} catch { Write-Output 'Local API is not running on port 3000.' }
