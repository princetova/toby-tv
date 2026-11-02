$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$apiDir = Join-Path $repoRoot 'apps\api'
$mobileDir = Join-Path $repoRoot 'apps\mobile'
$flutterPath = $null

if ($env:FLUTTER_ROOT) {
  $candidate = Join-Path $env:FLUTTER_ROOT 'bin\flutter.bat'
  if (Test-Path $candidate) { $flutterPath = $candidate }
}
if (-not $flutterPath) {
  $command = Get-Command flutter.bat -ErrorAction SilentlyContinue
  if ($command) { $flutterPath = $command.Source }
}

if (-not (Test-Path (Join-Path $apiDir 'package.json'))) {
  throw 'API project was not found.'
}
if (-not (Test-Path (Join-Path $mobileDir 'pubspec.yaml'))) {
  throw 'Flutter project was not found.'
}
if (-not (Test-Path (Join-Path $apiDir '.env'))) {
  throw 'The private API environment file was not found.'
}
if (-not (Test-Path (Join-Path $apiDir 'dist\main.js'))) {
  throw 'The API production build was not found. Run npm.cmd run build first.'
}
if (-not $flutterPath) {
  throw 'Flutter SDK was not found. Set FLUTTER_ROOT or add flutter.bat to PATH.'
}

if (Get-NetTCPConnection -LocalPort 3000 -State Listen -ErrorAction SilentlyContinue) {
  throw 'API port 3000 is already in use. Stop the existing process before starting the demo.'
}

Start-Process -FilePath 'cmd.exe' -ArgumentList '/k "npm.cmd run start"' -WorkingDirectory $apiDir

if (-not (Get-NetTCPConnection -LocalPort 5000 -State Listen -ErrorAction SilentlyContinue)) {
  $flutterCommand = '"{0}" run -d chrome --web-port 5000 --dart-define=API_BASE_URL=http://localhost:3000/api/v1/' -f $flutterPath
  Start-Process -FilePath 'cmd.exe' -ArgumentList "/k `"$flutterCommand`"" -WorkingDirectory $mobileDir
} else {
  Write-Output 'Flutter preview port 5000 is already in use; keeping the existing process.'
}

Write-Output 'API terminal started on port 3000.'
Write-Output 'Flutter Web terminal started on port 5000.'
Write-Output 'Stop both visible terminals with Ctrl+C after the demo.'
