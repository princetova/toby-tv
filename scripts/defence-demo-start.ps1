$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$apiDir = Join-Path $repoRoot 'apps\api'
$mobileDir = Join-Path $repoRoot 'apps\mobile'

if (-not (Test-Path (Join-Path $apiDir 'package.json'))) {
  throw 'API project was not found.'
}
if (-not (Test-Path (Join-Path $mobileDir 'pubspec.yaml'))) {
  throw 'Flutter project was not found.'
}

Start-Process -FilePath 'cmd.exe' -ArgumentList '/k', 'npm.cmd run start:dev' -WorkingDirectory $apiDir
Start-Process -FilePath 'cmd.exe' -ArgumentList '/k', 'flutter run -d chrome --web-port 5000 --dart-define=API_BASE_URL=http://localhost:3000/api/v1/' -WorkingDirectory $mobileDir

Write-Output 'API terminal started on port 3000.'
Write-Output 'Flutter Web terminal started on port 5000.'
Write-Output 'Stop both visible terminals with Ctrl+C after the demo.'
