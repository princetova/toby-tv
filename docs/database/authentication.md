# Authentication Data Model

The v0.3.0 authentication module owns three PostgreSQL tables.

## `users`

Stores one account identity, normalized unique email address, display name,
Argon2id password hash, verification status, terms acceptance, optional
marketing consent, and timestamps. Raw passwords are never persisted.

## `email_verification_codes`

Stores at most one current challenge per user. Only a SHA-256 hash of the
six-digit code combined with the server verification pepper is stored. Codes
expire after 15 minutes, are replaced on resend, and are locked after five
failed attempts.

## `auth_sessions`

Stores refresh-session families. Only SHA-256 refresh-token hashes are stored.
Rotation revokes the previous session and creates a successor in the same
family. The current row is claimed with a conditional update that requires it
to remain unrevoked; only one concurrent request can create a successor.
Losing a claim revokes the remaining active family. Expiry, user status, and
revocation are checked by the server on every refresh.

## Constraints and indexes

- `users.email` is unique after server-side lowercase normalization.
- Every challenge and session references one user with cascading cleanup.
- A user has at most one current verification challenge.
- Refresh-token hashes are unique.
- Session family, user, expiry, and challenge expiry fields are indexed for
  lifecycle queries and cleanup.

The committed Prisma migration is the reviewable source for exact PostgreSQL
types, foreign keys, enum values, and indexes.

## Database connections

`DATABASE_URL` is reserved for normal NestJS runtime database traffic.
`DIRECT_URL` is for Prisma migrations and database administration; Prisma
migration commands prefer it and fall back to `DATABASE_URL`, then the local
PostgreSQL development default. Both values are backend secrets and must never
be placed in Flutter or committed.

## Destructive integration-test guard

Repository integration-test cleanup is allowed only when the URL-decoded
database name is exactly `toby_tv_auth_test` and
`ALLOW_TEST_DATABASE_RESET=true`. The guard runs before Prisma construction
and before `deleteMany()`. Database names that only contain `test` are rejected.
