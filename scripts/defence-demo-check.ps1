$ErrorActionPreference = 'Stop'

$health = Invoke-WebRequest -UseBasicParsing 'http://localhost:3000/api/v1/health'
$ready = Invoke-WebRequest -UseBasicParsing 'http://localhost:3000/api/v1/health/ready'

if ($health.StatusCode -ne 200) { throw 'API liveness check failed.' }
if ($ready.StatusCode -ne 200) { throw 'API readiness check failed.' }

Write-Output 'API liveness: ready.'
Write-Output 'API database readiness: ready.'
Write-Output 'Open http://localhost:5000 for the Flutter Web preview.'
