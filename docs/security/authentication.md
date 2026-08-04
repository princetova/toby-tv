# Authentication Security Design

## Credentials

- Passwords must contain 15–128 Unicode characters.
- Spaces and passphrases are allowed; symbol and number composition rules are
  not imposed.
- Passwords are normalized to Unicode NFC without trimming before code-point
  length validation, hashing, and login verification.
- Passwords are hashed with Argon2id and a unique salt.
- The backend never returns or logs a password or password hash.

A compromised-password blocklist remains a release requirement before public
production launch. The current local milestone enforces length and avoids
composition rules but does not claim that external breach screening exists.

## Email verification

- Codes contain six decimal digits, expire after 15 minutes, and are generated
  with a cryptographically secure random source.
- Only a peppered hash is stored.
- Resending replaces the previous code.
- Five failed attempts lock the current code.
- Registration and resend use generic accepted responses to reduce account
  enumeration.

The `console` email adapter is development-only and is rejected when
`APP_ENV=production`.

## Sessions

- Access tokens are signed, audience- and issuer-bound, and expire after 15
  minutes by default.
- Refresh tokens are opaque 256-bit random values with a 30-day default expiry.
- Only refresh-token hashes are persisted.
- Every refresh atomically claims and rotates the current token. A lost claim
  or later reuse of a revoked token invalidates every still-active session in
  the associated family.
- Logout is idempotent and revokes the supplied refresh session.
- Flutter stores session material in platform secure storage and clears it when
  refresh fails or the user signs out.

## Integration-test reset safety

PostgreSQL repository integration tests are destructive and remain skipped
unless a dedicated database is explicitly supplied. Before Prisma is
constructed or any reset query can run, the test guard requires both:

- the URL-decoded `TEST_DATABASE_URL` database name to equal exactly
  `toby_tv_auth_test`; and
- `ALLOW_TEST_DATABASE_RESET` to equal exactly `true`.

Substring matches are not accepted. Names such as `contest_production`,
`test`, and `toby_tv_auth_test_backup`, malformed URLs, and every reset-flag
value other than the lowercase string `true` fail closed.

## Abuse and responses

- Global and authentication-specific rate limits reduce automated abuse.
- Invalid login responses do not distinguish an unknown email, wrong password,
  or inactive account.
- Request validation is allow-listed and rejects unknown fields.
- Error responses include a request identifier but exclude stack traces and
  sensitive internals.
- A shared rate-limit store is required before horizontally scaling production
  API instances.
