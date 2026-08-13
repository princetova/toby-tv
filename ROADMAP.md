# TOBY TV Roadmap

This roadmap describes the intended sequence to TOBY TV Version 1. Milestone contents may be refined through reviewed documentation and Architecture Decision Records. A milestone is not complete until its acceptance criteria, tests, and documentation are satisfied.

## v0.0.1 — Planning and architecture

**Status:** Completed.

Establish the product rules, five-system architecture, modular-monolith decision, contribution and security policies, documentation structure, roadmap, and handover baseline. No production application code is included.

## v0.1.0 — Repository and project foundation

**Status:** Completed.

Establish the approved repository layout, development tooling, environment configuration approach, automated quality checks, and initial project scaffolds. Record setup and validation instructions without adding product features prematurely.

## v0.2.0 — Flutter design system and onboarding

**Status:** Completed.

Create the approved Flutter design tokens, reusable components, responsive foundations, accessibility baseline, and onboarding experience based on reviewed product designs.

## v0.3.0 — Registration, verification and login

**Status:** Completed.

Implement secure account registration, user verification, login, session handling, error behavior, and the supporting API contracts and tests.

## v0.4.0 — Account and single profile

**Status:** Completed.

Implement account management and the single viewing profile. Enforce that one account belongs to one user and has no more than one profile.

## v0.5.0 — Catalogue, movies, series and episodes

**Status:** Completed.

Implement the authorized catalogue model and viewer experiences for movies,
series, seasons, episodes, metadata, availability, and publication state. This
milestone includes a public CC-licensed Big Buck Bunny demonstration through
Mux; it is not the production protected-playback architecture.

## v0.6.0 — Home, search, My List and Continue Watching

**Status:** Completed.

Implement discovery, search, saved titles, viewing progress, Continue Watching, pagination, and the relevant privacy and retention behavior.

Additional visual polish and broader catalogue population remain deferred to
later product work.

## v0.7.0 — HLS processing and video player

**Status:** Completed.

Implement the production-grade protected ingest and HLS-processing workflow,
object-storage and CDN integration, signed playback authorization, monitoring,
and playback failure recovery. The public v0.5 demo does not satisfy these
production security, rights-enforcement, or operational requirements.

The delivered milestone adds authenticated, short-lived signed Mux playback
and server-signed artwork for the existing CC-licensed demonstration. Its
legacy public Playback ID was removed after dependency and signed-path
validation.

Production-scale ingest automation, rights administration, and broader
licensed-content onboarding remain in v0.8. Monitoring, resilience, and
operational failure recovery remain in v0.9.

## v0.8.0 — Admin dashboard and legal content pipeline

**Status:** Completed.

Implement protected administrative workflows for metadata, rights evidence, media processing, review, publication, unpublication, audit events, and operational support.

The first vertical slice delivers server-enforced Firebase administrator
authorization, rights-evidence review, fail-closed viewer availability,
catalogue lifecycle controls, immutable audit events, and a responsive Flutter
operations dashboard. The second slice adds draft-only Mux Direct Upload
creation, verified/idempotent webhook-driven processing, signed-only media
attachment, stronger publication gates, and a responsive administrator upload
experience. Private rights-document storage, worker recovery, production
administrator provisioning, and broader operational resilience remain.

The delivered v0.8 implementation was manually accepted in Chrome: the
administrator dashboard opened for the development SUPER_ADMIN, catalogue
metadata and rights operations were accessible, ingestion status and retry
states were verified, and publication remained blocked until the required
rights and protected-media gates were satisfied.

Private rights-document storage, worker recovery, production administrator
provisioning, broader operational resilience, and automated production-scale
ingest remain future work.

## v0.9.0 — Testing and release candidate

Complete end-to-end, security, accessibility, performance, resilience, backup and recovery, observability, and release-readiness validation. Resolve release-blocking defects and finalize operational documentation.

## v1.0.0 — TOBY TV Version 1 production release

Release the approved Version 1 product after legal, security, operational, quality, and product acceptance criteria have been met.
