# Catalogue Database Design

The v0.5.0 catalogue is an additive PostgreSQL model owned by the NestJS
catalogue module.

## Tables

- `catalogue_titles`: common movie/series metadata, kind, unique slug,
  publication state, availability, poster/backdrop references and movie
  runtime. Optional playback-provider/reference and licence, attribution and
  rights-source fields describe authorized playable media.
- `catalogue_genres`: unique normalized genre names and slugs.
- `catalogue_title_genres`: composite-key many-to-many title membership.
- `catalogue_seasons`: ordered series children with unique
  `(series_id, season_number)`.
- `catalogue_episodes`: ordered season children with unique
  `(season_id, episode_number)`.

PostgreSQL stores only metadata and asset-reference strings. The Mux playback
reference used by the public Big Buck Bunny demo is public. No image, video,
Firebase credential, Mux secret or private playback token is stored in these
tables.

## Visibility rules

A viewer-visible record must satisfy all of the following:

1. `publication_state = PUBLISHED`;
2. `available_from` is null or no later than the current server time; and
3. `available_until` is null or later than the current server time.

The end boundary is exclusive. Episode reads additionally require their season
and series to satisfy the same rules. Published records require `published_at`.

## Constraints and indexes

- Slugs use lowercase alphanumeric segments separated by single hyphens.
- Release years are constrained to 1888–2200.
- Movie runtimes and episode runtimes must be positive; series title runtime is
  null.
- Availability end must be later than availability start when both exist.
- Composite uniqueness preserves deterministic season and episode ordering.
- Playback provider and reference are either both present or both null.
- Kind/publication/order, publication/window, genre joins and parent/order paths
  are indexed for bounded viewer reads.

## Development data

`npm run catalogue:seed:development` provides insert-only fictional metadata.
It fails before connecting unless `CATALOGUE_SEED_TARGET=development` and
`ALLOW_DEVELOPMENT_CATALOGUE_SEED=true` are both exact. The seed never updates
or deletes existing rows. It must not be run against an unidentified database.
