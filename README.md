# TOBY TV

TOBY TV is a free, mobile-first streaming platform for legally licensed, authorized, or otherwise approved movies and television series.

The product follows a deliberately simple account model: one account belongs to one user and contains one viewing profile. TOBY TV does not use a Netflix-style multiple-profile system.

## Development status

The repository is currently at **v0.0.1 — Planning and Architecture**. This milestone establishes the documentation needed to guide future implementation and handover.

**Production coding has not started.** No Flutter application, backend application, admin dashboard, database schema, or production infrastructure is implemented in this milestone.

## System overview

TOBY TV is planned as five cooperating systems:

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
- [`docs/database/`](docs/database/) — planned database documentation.
- [`docs/api/`](docs/api/) — planned API contracts and conventions.
- [`docs/security/`](docs/security/) — planned security architecture.
- [`docs/video-pipeline/`](docs/video-pipeline/) — planned media-processing and delivery pipeline.
- [`docs/handover/`](docs/handover/) — project handover guidance.

## Setup

Setup instructions will be added during **v0.1.0 — Repository and Project Foundation**, after the project structure and development tooling have been approved. There is currently no application to install or run.

## Content policy

Only content for which TOBY TV has documented legal authorization or approval may be ingested, published, or distributed.
