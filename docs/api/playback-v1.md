# Playback API v1

`POST /api/v1/playback/sessions` requires a valid Firebase ID token and a
verified email. The endpoint is rate limited, returns `Cache-Control: no-store`,
and accepts a catalogue title UUID plus an optional episode UUID.

```json
{
  "titleId": "uuid",
  "episodeId": "optional-uuid"
}
```

The server resolves the active account and its sole viewing profile from the
verified Firebase UID. It then requires the movie, or the complete
series/season/episode chain, to be published and inside its availability window.
No caller-supplied profile or ownership identifier is trusted.

On success the server signs a Mux video JWT with RS256, the protected playback
ID as `sub`, audience `v`, the configured Mux key ID, and an expiry approximately
five minutes in the future. The response contains only the temporary HTTPS HLS
URL and expiry:

```json
{
  "playbackUrl": "https://stream.mux.com/...m3u8?token=temporary-jwt",
  "expiresAt": "2026-08-09T12:05:00.000Z"
}
```

The URL must not be cached or persisted. Mux API credentials, signing private
keys, permanent signed URLs, and playback IDs are never returned separately.
Missing ownership, publication, availability, media, or provider configuration
fails with the generic `PLAYBACK_UNAVAILABLE` viewer response.
