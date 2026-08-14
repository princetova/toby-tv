# Defence-demo readiness

This checklist prepares a local or staging demonstration without exposing
credentials or changing production resources.

## Safe environment setup

- Keep `apps/api/.env` ignored and outside Git. Populate it from the private
  deployment secret store; never paste it into a terminal transcript.
- Set `APP_ENV=development` for a local demo and keep
  `ALLOW_TEST_DATABASE_RESET=false`, `ALLOW_DEVELOPMENT_CATALOGUE_SEED=false`,
  and `ALLOW_DEVELOPMENT_ADMIN_BOOTSTRAP=false` after any one-time setup.
- Set `APP_CORS_ORIGINS` to the exact HTTPS/localhost origin serving Flutter.
- Set Flutter `API_BASE_URL` with `--dart-define`; it must end in `/api/v1/` and
  must not contain a credential, token, or private host value.
- Use only the existing sanitized development administrator and fictional or
  CC-licensed catalogue content. Do not create production accounts for a
  defence demo.

## Start and check

From the repository root:

```powershell
.\scripts\defence-demo-start.ps1
.\scripts\defence-demo-check.ps1
```

The API runs on port 3000 and Flutter Web on port 5000. Confirm
`/api/v1/health` is live and `/api/v1/health/ready` is ready before signing
in. Stop each visible terminal with Ctrl+C when the demo ends.

## Demonstration path

1. Sign in as the existing verified development administrator.
2. Open Admin, inspect a draft title, and show the upload/processing/retry
   states and rights/publication gates.
3. Use the existing ready Big Buck Bunny title to demonstrate signed playback,
   artwork fallback/retry, Continue Watching, refresh, and resume.
4. Sign out and show that a non-admin receives a generic unauthorized response.

## Graceful fallback

If Supabase is unavailable, liveness may remain `200` while readiness returns
generic `503`; show the unavailable state and the recorded acceptance evidence
instead of changing data. If Mux is unavailable, keep the catalogue visible,
show the branded artwork/player retry state, and do not create a public
playback ID or bypass rights gates. Retry only after the dependency recovers.

## Release-blocking risks

Before a real deployment, an owner must verify backup restore/PITR, alert
routing, worker supervision, production secret injection, Firebase/Mux
connectivity, and a recovery drill. These are not claimed as completed by this
local readiness batch.
