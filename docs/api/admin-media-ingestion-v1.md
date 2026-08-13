# Admin media ingestion API (v0.8 work in progress)

All administrator routes below require a verified Firebase access token and a
server-resolved active administrator with either `SUPER_ADMIN` or
`CONTENT_ADMIN`. `RIGHTS_REVIEWER` cannot ingest media.

The API never accepts Mux API credentials from Flutter and never returns a Mux
API secret, signing private key, asset identifier, protected Playback ID, or
webhook secret to the client.

## Create a secure upload session

`POST /api/v1/admin/catalogue/:titleId/media-ingestion`

The title must exist and be in `DRAFT`. Only one `CREATED`, `UPLOADING`, or
`PROCESSING` job can exist for a title at a time.

Successful response:

```json
{
  "ingestionId": "uuid",
  "state": "CREATED",
  "uploadId": "safe-direct-upload-id",
  "uploadUrl": "short-lived-direct-upload-url",
  "uploadExpiresAt": "2026-08-12T00:15:00.000Z"
}
```

The upload URL is not stored in PostgreSQL and must not be logged. Flutter PUTs
the video bytes directly to the temporary URL; the video does not pass through
the NestJS filesystem.

## Read status

- `GET /api/v1/admin/catalogue/:titleId/media-ingestion/current`
- `GET /api/v1/admin/media-ingestion/:ingestionId`

Status responses contain only safe job metadata and one of:

- `CREATED`
- `UPLOADING`
- `PROCESSING`
- `READY`
- `FAILED`
- `CANCELLED`

## Client lifecycle actions

- `POST /api/v1/admin/media-ingestion/:ingestionId/uploading`
- `POST /api/v1/admin/media-ingestion/:ingestionId/failed`
- `POST /api/v1/admin/media-ingestion/:ingestionId/cancel`
- `POST /api/v1/admin/media-ingestion/:ingestionId/retry`

A content administrator can mutate only ingestion jobs they created. A super
administrator may operate any ingestion job. Retry creates a new Direct Upload
for the same draft title; it does not reuse an expired URL.

Cancellation cancels only a waiting Mux Direct Upload. It does not delete a Mux
asset, Playback ID, upload record, or signing key.

## Mux webhook

`POST /api/v1/mux/webhooks`

This route does not use Firebase authorization. It requires a valid Mux
`mux-signature` calculated over the raw request body. Requests that are
unsigned, malformed, invalid, or outside the configured timestamp tolerance
fail closed.

Webhook event IDs are stored uniquely with a SHA-256 payload digest. A repeated
event is acknowledged but is not processed a second time. Mux references are
cross-checked against the job before association, and terminal jobs never regress
when an older processing event arrives out of order.

Handled lifecycle signals include:

- `video.upload.asset_created`
- `video.upload.errored`
- `video.upload.cancelled`
- `video.asset.created`
- `video.asset.ready`
- `video.asset.errored`

When `video.asset.ready` arrives, the server accepts only a Playback ID whose
policy is `signed`. The catalogue's legacy `playback_ref` is explicitly kept
`NULL`. If no signed Playback ID exists, the ingestion fails closed.
