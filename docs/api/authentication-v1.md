# Authentication API v1

Firebase Authentication owns registration, email verification, password
sign-in, password-reset email, persisted Firebase sessions, and sign-out. The
Flutter client never sends a password or Firebase refresh token to NestJS.

All endpoints use the `/api/v1` base path and require a verified Firebase ID
token in `Authorization: Bearer <firebase-id-token>`.

## `POST /auth/profile`

Creates or updates the TOBY TV profile linked to the verified Firebase `uid`
and token email. This call may occur before email verification so registration
details are preserved.

```json
{
  "displayName": "Toby Viewer",
  "acceptsTerms": true,
  "marketingOptIn": false
}
```

The response is the public profile:

```json
{
  "id": "uuid",
  "displayName": "Toby Viewer",
  "email": "viewer@example.com"
}
```

## `GET /auth/me`

Returns the public TOBY TV profile only when the Firebase email is verified and
the PostgreSQL profile is active. Token verification refreshes the stored email
and activation state. Missing profiles, unverified email, disabled accounts,
and invalid or revoked Firebase tokens fail with the shared safe error envelope.

Historical custom verification and session tables remain in PostgreSQL for
migration safety, but their endpoints and credential logic are not active.

## Single viewing profile

The following endpoints require a verified Firebase ID token and derive the
owner solely from its `uid`; request bodies never accept a user or owner id.

- `GET /profile` returns the caller's sole viewing profile.
- `POST /profile` creates it and returns `409` if one already exists.
- `PATCH /profile` updates its name or future-facing avatar key.

The profile name contains 1-80 characters. Another Firebase user receives
`404` rather than access to a profile they do not own.
