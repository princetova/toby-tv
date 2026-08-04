# Authentication API v1

## Conventions

- Base path: `/api/v1`.
- Requests and responses use JSON unless a response has no body.
- Email addresses are trimmed and normalized to lowercase by the server.
- Passwords are normalized to Unicode NFC without trimming. Registration
  validates 15–128 Unicode code points before hashing, and login applies the
  same normalization before verification.
- Times are ISO 8601 UTC values.
- Validation and authentication failures use the shared error envelope.
- Registration and resend responses do not reveal whether an account exists.

```json
{
  "error": {
    "code": "VALIDATION_ERROR",
    "message": "The request could not be processed.",
    "details": [],
    "requestId": "request-id"
  }
}
```

## Registration and verification

### `POST /auth/register`

Creates or refreshes a pending registration and sends a six-digit email code.
Returns `202 Accepted` for new, pending, and already-active email addresses.

```json
{
  "displayName": "Toby Viewer",
  "email": "viewer@example.com",
  "password": "a long memorable passphrase",
  "acceptsTerms": true,
  "marketingOptIn": false
}
```

```json
{
  "status": "verification_required",
  "email": "viewer@example.com",
  "delivery": {
    "channel": "email",
    "destination": "vi••••@example.com"
  },
  "expiresInSeconds": 900
}
```

### `POST /auth/resend-verification`

Invalidates the previous code when a pending account exists and returns the
same generic `202 Accepted` shape as registration.

### `POST /auth/verify-email`

Consumes a valid code, activates the account, and creates an authenticated
session. A code expires after 15 minutes and is locked after five failed
attempts.

```json
{
  "email": "viewer@example.com",
  "code": "123456"
}
```

The successful response contains the public user and session response defined
below.

## Login and session endpoints

### `POST /auth/login`

Accepts `email` and `password`. Incorrect credentials, an unknown account, and
an inactive account all return the same `INVALID_CREDENTIALS` response.

### `POST /auth/refresh`

Accepts a refresh token, atomically claims and revokes it, and returns a newly
rotated session. Concurrent or sequential reuse revokes the associated token
family.

### `POST /auth/logout`

Accepts a refresh token, revokes its session when present, and always returns
`204 No Content`.

### `GET /auth/me`

Requires `Authorization: Bearer <access-token>` and returns the active public
user.

## Session response

```json
{
  "user": {
    "id": "uuid",
    "displayName": "Toby Viewer",
    "email": "viewer@example.com"
  },
  "session": {
    "accessToken": "signed-access-token",
    "refreshToken": "opaque-refresh-token",
    "accessTokenExpiresInSeconds": 900,
    "refreshTokenExpiresAt": "2026-09-02T12:00:00.000Z"
  }
}
```

The Flutter client stores the refresh token in platform secure storage. It
must never store a password or log either token.
