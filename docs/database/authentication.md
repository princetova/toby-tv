# Authentication Data Model

## `users`

The TOBY TV profile remains in PostgreSQL. `firebase_uid` uniquely links the
profile to Firebase Authentication. Email, display name, verification-derived
status, terms acceptance, marketing preference, and timestamps remain owned by
the NestJS/Prisma profile layer. `password_hash` is nullable because Firebase
owns new credentials; legacy hashes are not used by the active runtime.

## Historical tables

`email_verification_codes` and `auth_sessions` are intentionally retained so
the Firebase migration is non-destructive. The active runtime neither creates
nor consumes custom verification codes or custom refresh sessions. Old
committed migrations are not edited.

## Database connections and migration safety

`DATABASE_URL` is the NestJS runtime connection. `DIRECT_URL` is the Prisma
migration connection. Both are backend secrets. The Firebase identity migration
only adds the nullable unique `firebase_uid` column/index and makes the obsolete
password hash nullable; it does not delete data or tables.

Destructive repository-test cleanup is allowed only when the decoded database
name is exactly `toby_tv_auth_test` and
`ALLOW_TEST_DATABASE_RESET=true`, before Prisma is constructed.

## `viewing_profiles`

Each row belongs to one `users` row. A unique constraint on `user_id` is the
database-level guarantee that an account cannot have a second viewing profile.
The profile stores its display name and an optional neutral `avatar_key` for
future extension; this milestone does not add uploaded files or a storage
service. Profile APIs resolve the owner only through the verified Firebase uid.
