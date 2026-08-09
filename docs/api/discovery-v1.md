# Discovery, My List and Progress API v1

All endpoints require a verified Firebase ID token. Personalized reads and
mutations resolve the caller's sole viewing profile from the verified Firebase
uid; callers never submit or select a profile owner.

## Home

`GET /api/v1/discovery/home`

Returns a currently available featured title, meaningful unfinished Continue
Watching entries and non-empty honest rails: My List, Recently Added, Movies,
Series and Animation. The API does not describe these rails as recommendations.

## My List

- `GET /api/v1/my-list?limit=20&cursor=<opaque>`
- `POST /api/v1/my-list/:titleId`
- `DELETE /api/v1/my-list/:titleId`
- `GET /api/v1/my-list/:titleId/status`

Movies and series are supported. Add is idempotent and the database prevents a
duplicate profile/title pair. Unknown, unpublished or unavailable content is
not disclosed and cannot be added. Removal is idempotent and scoped to the
authenticated profile.

## Continue Watching and progress

- `GET /api/v1/watch-progress?limit=20&cursor=<opaque>`
- `GET /api/v1/watch-progress/titles/:titleId?episodeId=<uuid>`
- `PATCH /api/v1/watch-progress/titles/:titleId`
- `DELETE /api/v1/watch-progress/:progressId`

Progress accepts a title UUID, an optional episode UUID, integer playback
position and known duration. The server clamps position to `0..duration` and
derives completion at 90 percent; clients cannot set completion directly.
Continue Watching includes only unfinished entries beyond 30 seconds, ordered
by most recent watch time. Completed records remain available as bounded history
but are excluded from this rail. Deletes can affect only the caller's profile.

All list endpoints constrain `limit` to 1â€“50 and return `nextCursor`, which is
opaque and must be returned unchanged. Errors use the shared API envelope.
