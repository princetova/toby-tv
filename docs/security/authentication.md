# Authentication Security Design

## Firebase credentials

- Firebase Authentication owns password storage, verification links, reset
  links, session persistence, and revocation.
- The Flutter application preserves the TOBY TV 15-128 Unicode-code-point
  password policy and NFC normalization without trimming before calling
  Firebase.
- Raw passwords and Firebase refresh tokens never reach NestJS or PostgreSQL.
- NestJS verifies Firebase ID tokens with the Admin SDK and trusts only the
  verified `uid`, email, and email-verification claim.
- The Admin service-account JSON and API `.env` remain outside version control.

## Profile authorization

Each PostgreSQL user has at most one unique Firebase `uid`. Existing users may
be linked by their normalized unique email once; an email already linked to a
different Firebase identity fails closed. Disabled profiles remain disabled.
`GET /auth/me` requires both a verified Firebase email and an active profile.

## Integration-test reset safety

PostgreSQL repository integration tests remain skipped unless the decoded
database name equals exactly `toby_tv_auth_test` and
`ALLOW_TEST_DATABASE_RESET=true`. The guard runs before Prisma construction or
any `deleteMany()` operation. Substring matches and every other flag value fail
closed.

Historical password, verification-code, and refresh-session rows are retained
but no longer participate in the active runtime.
