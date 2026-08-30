# Secure media ingestion persistence

Migration: `20260812000100_secure_media_ingestion`

The migration is additive. It creates the `MediaIngestionState` enum,
`media_ingestion_jobs`, and `mux_webhook_events`. It does not reset, truncate,
delete, or rewrite existing catalogue, rights, playback, administrator, Mux, or
audit data.

## `media_ingestion_jobs`

Each row belongs to an existing catalogue title and the administrator who
created the upload. It stores only durable operational references and status:

- safe Mux Direct Upload identifier
- safe Mux asset identifier after processing starts
- protected signed Playback ID after the asset is ready
- state and timestamps
- bounded, viewer-safe failure code/message

The temporary Direct Upload URL is deliberately not persisted.

A PostgreSQL partial unique index enforces at most one active job per title for
`CREATED`, `UPLOADING`, and `PROCESSING`, including concurrent requests.

A `READY` database constraint requires both a Mux asset reference and protected
Playback ID.

## `mux_webhook_events`

Each verified webhook event stores only:

- unique Mux event ID
- event type
- SHA-256 digest of the received payload
- optional linked ingestion job
- Mux/receive/process timestamps

The full webhook payload is not persisted. The unique event ID provides the
persistence boundary for replay/idempotency protection.

## Publication boundary

Media ingestion is permitted only while the title is `DRAFT`. Media becoming
`READY` does not publish a title. Publication separately requires:

1. an `APPROVED` catalogue lifecycle state;
2. ready Mux media with a protected signed Playback ID;
3. complete required metadata;
4. valid availability dates (including a non-expired end date when present); and
5. currently valid `APPROVED` rights evidence.

Viewer catalogue/discovery/playback remain governed by the existing fail-closed
publication, availability, rights, ownership, and protected-playback rules.

## Recovery boundary

Non-terminal rows are durable across browser and API restarts. Status reads
query Mux with backend-only credentials and reconcile remote upload/asset state
into an explicit local transition and immutable audit event. Retry creates a
new row and secure Direct Upload; it never deletes or reuses the earlier Mux
resource. No new database migration is required for this recovery behavior.
