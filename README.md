# TOBY TV

TOBY TV is a free, mobile-first streaming platform for legally licensed, authorized, or otherwise approved movies and television series.

The product follows a deliberately simple account model: one account belongs to one user and contains one viewing profile. TOBY TV does not use a Netflix-style multiple-profile system.

## Development status

The repository has completed **v0.5.0 — Catalogue and Licensed Demo
Playback**, building on Firebase-backed authentication and the protected,
one-profile-per-account viewer experience. It includes catalogue browsing and
a public CC BY 3.0 Big Buck Bunny Mux playback demonstration.

The **v0.6.0 Home, Search, My List and Continue Watching** milestone is now in
progress on its feature branch. Protected production playback, the admin
dashboard and production infrastructure remain future milestone work.

## System overview

TOBY TV is organized as five cooperating systems:

1. **Flutter mobile application** — the mobile-first viewer experience.
2. **Backend API and authentication** — business rules, accounts, authorization, and application APIs.
3. **PostgreSQL content and metadata database** — structured product, account, catalogue, and rights metadata.
4. **Video processing, object storage, and CDN** — media ingestion, HLS processing, storage, delivery, and protected playback.
5. **Admin content-management dashboard** — controlled management of catalogue data, publishing, and the legal content pipeline.

Version 1 will use a modular-monolith backend architecture. See [ARCHITECTURE.md](ARCHITECTURE.md) and [ADR-001](docs/adr/ADR-001-modular-monolith.md) for the decision and its rationale.

## Repository navigation

- [ARCHITECTURE.md](ARCHITECTURE.md) — system boundaries and architectural principles.
- [ROADMAP.md](ROADMAP.md) — planned milestones from v0.0.1 to v1.0.0.
- [CHANGELOG.md](CHANGELOG.md) — notable project changes by version.
- [CONTRIBUTING.md](CONTRIBUTING.md) — branch, pull-request, commit, testing, and documentation expectations.
- [SECURITY.md](SECURITY.md) — security policy and responsible reporting guidance.
- [`docs/adr/`](docs/adr/) — Architecture Decision Records.
- [`docs/versions/`](docs/versions/) — milestone definitions and status records.
- [`docs/database/`](docs/database/) — database design and persistence notes.
- [`docs/api/`](docs/api/) — API contracts and conventions.
- [`docs/security/`](docs/security/) — security architecture and controls.
- [`docs/video-pipeline/`](docs/video-pipeline/) — planned media-processing and delivery pipeline.
- [`docs/handover/`](docs/handover/) — project handover guidance.

## Setup

Flutter setup, authentication API connection, validation, Android launch, and
Chrome development-preview instructions are available in
[`apps/mobile/README.md`](apps/mobile/README.md). Backend and PostgreSQL setup is
documented in [`apps/api/README.md`](apps/api/README.md).

## Content policy

Only content for which TOBY TV has documented legal authorization or approval may be ingested, published, or distributed.
