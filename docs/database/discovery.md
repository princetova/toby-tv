# Discovery, My List and Progress Database

The additive v0.6 migration creates `my_list_entries` and `watch_progress`. It
does not modify or delete existing account, profile, catalogue or playback data.

## Ownership and uniqueness

- Every row references one `viewing_profiles` row. API access first resolves
  that profile through an active user with the verified Firebase uid.
- `my_list_entries` has a unique `(profile_id, title_id)` constraint.
- `watch_progress` has a unique `(profile_id, content_key)` constraint. A check
  constraint derives the key from either its movie/title UUID or episode UUID,
  preventing multiple active progress rows for the same playable item.
- Foreign keys cascade only when their owning profile or catalogue record is
  intentionally removed by a later administrative lifecycle operation.

## Progress rules

`position_seconds` is constrained between zero and positive
`duration_seconds`. The API owns the 90-percent completion calculation and
updates `last_watched_at` for stable recency ordering. Continue Watching queries
exclude completed and 30-seconds-or-less entries while retaining the row as
useful viewing history. The viewer-facing removal endpoint deletes only a row
owned by the authenticated profile.

The v0.6 milestone adds no cross-profile sharing, recommendation scoring,
download state or raw Firebase/Mux credentials.
