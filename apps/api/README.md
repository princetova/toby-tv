# TOBY TV API

NestJS modular-monolith backend for TOBY TV. The current v0.3.0 slice provides
registration, email verification, password login, refresh-token rotation,
session restoration, logout, and the authenticated-user endpoint.

## Local setup

1. Copy `.env.example` to `.env`, fill the database connection placeholders,
   and replace both authentication secrets with independent random values of
   at least 32 bytes.
2. From the repository root, start PostgreSQL with `docker compose up -d
   postgres`.
3. From this directory, run `npm install`.
4. Apply migrations with `npm run prisma:migrate`.
5. Start the API with `npm run start:dev`.

The API listens at `http://localhost:3000/api/v1` by default. In development,
verification codes are written to the API console. That adapter cannot start
when `APP_ENV=production`.

## Database connection secrets

- `DATABASE_URL` is the NestJS runtime connection for normal application
  database traffic.
- `DIRECT_URL` is the direct connection used by Prisma migration commands and
  database administration. The running NestJS application does not use it.

Both values are backend secrets. Keep them in the ignored API `.env` or the
backend deployment environment; never put them in Flutter or commit them.

## Validation

```text
npm run typecheck
npm test
npm run build
```

The refresh-rotation integration suite can reset data only when both safety
requirements are satisfied:

- the URL-decoded database name in `TEST_DATABASE_URL` equals exactly
  `toby_tv_auth_test`; and
- `ALLOW_TEST_DATABASE_RESET` equals exactly `true`.

Names that merely contain `test` are rejected, including `test`,
`contest_production`, and `toby_tv_auth_test_backup`. The guard is evaluated
before `PrismaService` is constructed and before any `deleteMany()` call. If
`TEST_DATABASE_URL` is absent, the five PostgreSQL repository tests are
reported as skipped. If it is present but either safety requirement fails,
the test run stops without connecting to or resetting the database.

API behavior is documented in
[`docs/api/authentication-v1.md`](../../docs/api/authentication-v1.md).
