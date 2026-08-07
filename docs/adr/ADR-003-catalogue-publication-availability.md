# ADR-003: Model Catalogue Publication and Availability Explicitly

## Status

Accepted for the v0.5.0 catalogue implementation.

## Context

Viewer catalogue reads must distinguish editorial publication from time-bound
availability. A title can be structurally valid while remaining a draft,
scheduled for the future, expired, or archived. Series also require durable,
ordered seasons and episodes without coupling metadata storage to future media
storage or playback systems.

## Decision

- Movies and series share a `catalogue_titles` aggregate distinguished by a
  constrained kind.
- Genres use normalized catalogue and join tables so filtering stays indexed
  and titles may have multiple genres.
- Series own ordered seasons; seasons own ordered episodes. Composite unique
  constraints prevent duplicate season and episode numbers.
- Titles, seasons and episodes each carry a publication state and an optional
  half-open availability window: `available_from <= now < available_until`.
- Viewer reads require `PUBLISHED` and a currently valid window at every
  applicable parent level.
- PostgreSQL stores metadata and bounded asset references only. Artwork and
  video binaries remain outside the database.
- Viewer catalogue reads are global to authenticated, verified users; Firebase
  uid verifies the caller but does not create per-user catalogue ownership.
- Pagination uses a stable keyset ordered by release year descending and UUID
  ascending, represented to clients as an opaque cursor.

## Consequences

- Draft, scheduled, expired and archived records fail closed from viewer APIs.
- Database constraints and indexes protect ordering and common visibility
  reads independently of future administration tooling.
- Future media, rights and personalization modules can reference catalogue IDs
  without changing this aggregate.
- PostgreSQL cannot directly constrain a season's referenced title to the
  `SERIES` kind; future trusted catalogue mutation services must enforce that
  rule transactionally.

## Alternatives considered

- Separate movie and series title tables were rejected because their shared
  browse metadata and filtering behavior would be duplicated.
- A genre string array was rejected because normalization provides clearer
  uniqueness and indexed filtering.
- A single publication boolean was rejected because it cannot represent draft,
  archived and time-window states safely.
