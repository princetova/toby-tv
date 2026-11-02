$ErrorActionPreference = 'Stop'

$health = Invoke-WebRequest -UseBasicParsing 'http://localhost:3000/api/v1/health'

if ($health.StatusCode -ne 200) { throw 'API liveness check failed.' }

Write-Output 'API liveness: ready.'
try {
  $ready = Invoke-WebRequest -UseBasicParsing 'http://localhost:3000/api/v1/health/ready'
  if ($ready.StatusCode -eq 200) {
    Write-Output 'API database readiness: ready.'
  } else {
    Write-Output "API database readiness: degraded (HTTP $($ready.StatusCode)); use the documented fallback."
  }
} catch {
  $status = $_.Exception.Response.StatusCode.value__
  if ($status -eq 503) {
    Write-Output 'API database readiness: degraded (HTTP 503); use the documented fallback.'
  } else {
    throw 'API readiness check failed.'
  }
}
Write-Output 'Open http://localhost:5000 for the Flutter Web preview.'
