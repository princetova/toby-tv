# TOBY TV Architecture

## Status and scope

This document defines the approved high-level architecture for TOBY TV Version 1. It establishes system boundaries and decision-making rules; it does not claim that any production system has been implemented.

## Version 1 architectural style

The main business backend will be a **modular monolith**. Account, authentication, catalogue, playback authorization, list, history, and administration capabilities will be organized as explicit modules inside one deployable backend application, with clear interfaces and ownership boundaries.

Microservices are not being used initially because they would introduce service discovery, distributed tracing, network failure modes, cross-service data consistency, additional deployment pipelines, and higher operational cost before the product has demonstrated a need for that complexity. A modular monolith keeps Version 1 easier to build, test, deploy, understand, and hand over while preserving boundaries that can support later extraction.

Media processing may run as a separate worker because transcoding is asynchronous, compute-intensive work with different scaling and failure characteristics. The primary business backend remains a modular monolith.

## 1. Flutter mobile application

The Flutter application will provide the mobile-first viewing experience, including onboarding, authentication, the single user profile, catalogue browsing, search, My List, Continue Watching, and HLS playback.

Planned responsibilities and boundaries will be refined during the relevant roadmap milestones. The client must not be trusted to make final authorization, entitlement, publishing, or rights decisions.

## 2. Backend API and authentication

The backend will expose application APIs, authenticate users and administrators, enforce authorization, coordinate business workflows, and issue protected playback access when the user and content are eligible.

The Version 1 backend runtime is Node.js with TypeScript, NestJS, Prisma ORM,
and PostgreSQL. The decision is recorded in
[`ADR-002`](docs/adr/ADR-002-nestjs-prisma-postgresql.md). Public and
administrative surfaces must be separated by authorization policy even when
they are deployed together.

## 3. PostgreSQL content and metadata database

PostgreSQL will be the system of record for structured account, single-profile, catalogue, episodic, rights, list, history, publication, and audit metadata.

The database design must enforce the rule that an account has at most one viewing profile. Binary video assets do not belong in PostgreSQL; the database will hold references and delivery metadata for media stored elsewhere.

## 4. Video processing, object storage, and CDN

The video platform will accept only authorized source media, process it into approved streaming formats such as HLS, store source and derived assets in object storage, and deliver playback through a CDN.

Playback access will be time-limited and signed. Processing status, retries, integrity checks, observability, and rights validation will be specified before production ingestion begins.

## 5. Admin content-management dashboard

The admin dashboard will provide authorized staff with controlled workflows for catalogue metadata, media ingestion, rights evidence, review, publication, unpublication, and operational visibility.

Administrator access requires stronger controls and auditability than general viewer access. The dashboard must not create a path around backend authorization or legal publishing checks.

## Cross-system principles

- One account represents one user and has one viewing profile.
- Only legally licensed, authorized, or approved content may be published.
- Server-side rules are authoritative for access, publishing, and playback.
- Modules and systems must have documented ownership and interfaces.
- Security, observability, testability, and maintainability are design requirements.
- Documentation must remain sufficient for another team to operate and extend the product.

## Planned architecture artifacts

The following artifacts are intentionally placeholders for later approved work:

- **System and deployment diagrams:** system context, containers, deployment topology, trust boundaries, and operational dependencies.
- **API contracts:** endpoint definitions, schemas, authentication requirements, error formats, pagination, versioning, and OpenAPI output.
- **Database design:** conceptual and logical models, constraints, indexes, migrations, retention, backup, and recovery procedures.
- **Security architecture:** threat model, identity flows, authorization model, secret handling, administrator protections, audit events, and incident response.
- **Video pipeline:** ingest, validation, transcoding, packaging, storage, CDN delivery, signed playback, retries, and monitoring.

The corresponding documentation areas exist under [`docs/`](docs/).

## Architecture governance

Any architectural change that materially affects system boundaries, persistence, security, deployment, integration contracts, or operational ownership requires an **Architecture Decision Record (ADR)** before implementation. ADRs must describe the context, decision, consequences, alternatives where relevant, and conditions that would trigger review.
