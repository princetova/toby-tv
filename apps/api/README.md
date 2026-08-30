# TOBY TV API

NestJS modular-monolith backend for TOBY TV. Firebase Authentication owns
registration, email verification, password sign-in, password reset, persisted
sessions, and sign-out. NestJS verifies Firebase ID tokens and stores the TOBY
TV profile and marketing preference in PostgreSQL.
The v0.4.0 slice adds the account's sole viewing profile, scoped by the
verified Firebase uid and enforced by a unique PostgreSQL owner constraint.
The v0.5.0 slice adds authenticated, availability-safe movie, series, season
and episode catalogue reads plus public playback and attribution metadata for
the CC BY 3.0 Big Buck Bunny development demonstration.
The completed v0.6.0 slice adds profile-scoped discovery, My List, catalogue
search and watch progress without changing Firebase authentication ownership.
The completed v0.7.0 slice adds Firebase-protected, short-lived signed Mux
playback sessions and server-signed thumbnail artwork. The legacy public demo
Playback ID has been removed. The v0.8.0 work adds a server-authorized admin
foundation, rights review, fail-closed publication, and immutable audit events.

## Local setup

1. Copy `.env.example` to `.env`, fill the database connection placeholders,
   set the Firebase project ID, and point `GOOGLE_APPLICATION_CREDENTIALS` to a
   private Firebase Admin service-account JSON outside this repository.
   Add the private Mux URL-signing key ID and one-time Base64 private key only
   to the ignored `.env`; never put them in Flutter or source control.
   Keep both Mux token TTL settings at five minutes or less. Configure
   `MUX_DIRECT_UPLOAD_TIMEOUT_SECONDS` for the largest expected upload and
   connection speed; the development template uses six hours and rejects
   values beyond Mux's seven-day maximum.
2. From the repository root, start PostgreSQL with `docker compose up -d
   postgres`.
3. From this directory, run `npm install`.
4. Apply migrations with `npm run prisma:migrate`.
5. Start the API with `npm run start:dev`.

The API listens at `http://localhost:3000/api/v1` by default. Flutter sends a
Firebase ID token as a Bearer token. Raw passwords and Firebase refresh tokens
must never be sent to this API or stored in PostgreSQL.

Liveness and readiness are available without authentication at
`GET /api/v1/health` and `GET /api/v1/health/ready`. Liveness does not touch
the database. Readiness performs a bounded database probe and returns a
generic 503 response when the API cannot safely serve requests; it never
returns connection details. Use readiness for a demo/deployment check, not as
proof that Firebase or Mux credentials are valid.

## Database connection secrets

- `DATABASE_URL` is the NestJS runtime connection for normal application
  database traffic.
- `DIRECT_URL` is the direct connection used by Prisma migration commands and
  database administration. The running NestJS application does not use it.

Both values are backend secrets. Keep them in the ignored API `.env` or the
backend deployment environment; never put them in Flutter or commit them.
Production deployments must inject secrets through the platform secret store,
use HTTPS origins in `APP_CORS_ORIGINS` and `MUX_DIRECT_UPLOAD_CORS_ORIGIN`,
and keep development bootstrap/seed flags disabled.

## Validation

```text
npm run typecheck
npm test
npm run build
```

The PostgreSQL repository integration suite can reset data only when both safety
requirements are satisfied:

- the URL-decoded database name in `TEST_DATABASE_URL` equals exactly
  `toby_tv_auth_test`; and
- `ALLOW_TEST_DATABASE_RESET` equals exactly `true`.

Names that merely contain `test` are rejected, including `test`,
`contest_production`, and `toby_tv_auth_test_backup`. The guard is evaluated
before `PrismaService` is constructed and before any `deleteMany()` call. If
`TEST_DATABASE_URL` is absent, the PostgreSQL repository test is reported as
skipped. If it is present but either safety requirement fails,
the test run stops without connecting to or resetting the database.

API behavior is documented in
[`docs/api/authentication-v1.md`](../../docs/api/authentication-v1.md) and
[`docs/api/catalogue-v1.md`](../../docs/api/catalogue-v1.md), plus the
[`discovery contract`](../../docs/api/discovery-v1.md) and
[`playback contract`](../../docs/api/playback-v1.md).
The protected administrative contract is documented in
[`docs/api/admin-v1.md`](../../docs/api/admin-v1.md).
Secure media recovery and local webhook restarts are documented in
[`docs/api/admin-media-ingestion-v1.md`](../../docs/api/admin-media-ingestion-v1.md)
and
[`docs/operations/mux-webhook-development.md`](../../docs/operations/mux-webhook-development.md).
Custom poster/backdrop upload, validation, fallback, and object-storage
provisioning are documented in
[`docs/api/admin-custom-artwork-v1.md`](../../docs/api/admin-custom-artwork-v1.md).

Custom artwork uses an optional S3-compatible object store through a
backend-only adapter. Configure all `ARTWORK_STORAGE_*` values together in the
ignored `apps/api/.env`; partial configuration fails closed and credentials are
never sent to Flutter. PostgreSQL stores image metadata and a versioned public
reference only, never image bytes or temporary upload URLs.

The optional development seed inserts fictional metadata and the CC-licensed
Big Buck Bunny demonstration. It fails before a database connection unless
both `CATALOGUE_SEED_TARGET=development` and
`ALLOW_DEVELOPMENT_CATALOGUE_SEED=true` are exact. It never updates or deletes
existing records and must never be enabled for an unidentified database.

## First development administrator

Administrator roles live only in PostgreSQL and are resolved after Firebase
token verification. Flutter never assigns or submits a role, and there is no
role-management API. To assign the first development administrator, copy the
target account's Firebase UID from the Firebase console into the ignored
`apps/api/.env`, then temporarily set all of the following exact values:

```text
NODE_ENV=development
ADMIN_BOOTSTRAP_TARGET=development
ALLOW_DEVELOPMENT_ADMIN_BOOTSTRAP=true
ADMIN_BOOTSTRAP_FIREBASE_UID=<development Firebase UID>
ALLOW_TEST_DATABASE_RESET=false
```

Run `npm.cmd run admin:bootstrap:development` exactly once from `apps/api`.
The command requires an existing active, email-verified TOBY TV user and aborts
if any administrator already exists. Immediately restore the target to
`not-confirmed`, the allow flag to `false`, and remove the UID. Never commit the
UID or run this command against production.
