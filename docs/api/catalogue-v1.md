# Catalogue API v1

All catalogue endpoints live under `/api/v1/catalogue` and require a valid
Firebase ID token in the `Authorization: Bearer` header. The Firebase email
must be verified. Catalogue reads are shared viewer data and are not scoped to
one user's uid after authentication.

Every endpoint returns only records whose publication state is `PUBLISHED` and
whose half-open availability window contains the current server time. Parent
series and season visibility is required before episodes are returned.

## Browse catalogue

`GET /catalogue?type=movie|series&genre=<slug>&limit=20&cursor=<opaque>`

- `type`, `genre` and `cursor` are optional.
- `limit` defaults to 20 and is constrained to 1–50.
- Results are ordered by release year descending and stable UUID ascending.
- `cursor` is opaque and must be returned unchanged by clients.

```json
{
  "items": [
    {
      "id": "uuid",
      "kind": "MOVIE",
      "title": "Lumen Drift",
      "slug": "lumen-drift",
      "synopsis": "Fictional development synopsis.",
      "releaseYear": 2026,
      "maturityRating": "PG",
      "runtimeMinutes": 104,
      "posterRef": "abstract://catalogue/lumen-drift/poster",
      "backdropRef": "abstract://catalogue/lumen-drift/backdrop",
      "artworkExpiresAt": null,
      "playbackAvailable": false,
      "licenceName": null,
      "attributionText": null,
      "rightsSourceUrl": null,
      "availableFrom": "2026-01-01T00:00:00.000Z",
      "availableUntil": "2028-01-01T00:00:00.000Z",
      "genres": [{ "name": "Drama", "slug": "drama" }]
    }
  ],
  "genres": [{ "name": "Drama", "slug": "drama" }],
  "nextCursor": null
}
```

## Movie and series details

- `GET /catalogue/movies/:slug`
- `GET /catalogue/series/:slug`

Both return the title representation shown above. A wrong kind, unknown slug,
or unavailable record returns the normal API error envelope with
`MOVIE_NOT_FOUND` or `SERIES_NOT_FOUND` and status 404.

`playbackAvailable` reports whether protected playback is configured without
returning a playback ID, permanent stream URL, signed URL, token, Mux API
credential, or signing secret. Clients obtain an expiring viewer URL from the
separate authenticated playback-session endpoint. Big Buck Bunny continues to
return its public licence and attribution metadata.

Protected Mux artwork uses short-lived HTTPS `posterRef` and `backdropRef`
values minted by NestJS from the protected playback reference. The associated
`artworkExpiresAt` value lets clients avoid stale requests and reload the
authenticated catalogue response. Catalogue and discovery responses use
`Cache-Control: no-store`; clients must not persist their URLs or tokens. A
signing failure returns null artwork references so the branded fallback is used.

## Search

`GET /catalogue/search?q=<text>&type=movie|series&genre=<slug>&limit=20&cursor=<opaque>`

- `q` is trimmed, required and limited to 1â€“100 characters.
- `type`, `genre` and `cursor` are optional; `limit` is constrained to 1â€“50.
- Search is case-insensitive by title and returns only currently visible content.
- Results use stable title/UUID ordering and an opaque cursor.

## Seasons and episodes

- `GET /catalogue/series/:slug/seasons`
- `GET /catalogue/series/:slug/seasons/:seasonNumber/episodes`
- `GET /catalogue/series/:slug/seasons/:seasonNumber/episodes/:episodeNumber`

Collection endpoints return `{ "items": [...] }`. Seasons are ascending by
`seasonNumber`; episodes are ascending by `episodeNumber`. Episode responses
include title, synopsis, runtime, artwork reference, availability dates and
`isAvailable: true`. Unavailable records are not disclosed.

## Errors and validation

All validation and domain failures use the shared `error.code`,
`error.message`, `error.details` and `error.requestId` envelope. Invalid cursor,
slug, season, episode or limit values fail before an unbounded query can run.
