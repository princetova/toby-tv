# ADR-002: Use NestJS, Prisma ORM, and PostgreSQL for the Version 1 Backend

## Status

Accepted for v0.3.0 implementation.

## Context

ADR-001 requires one modular-monolith business backend backed by PostgreSQL,
but intentionally postponed the runtime, framework, and persistence tooling.
Authentication is the first milestone that needs a trusted server, durable
transactions, schema migrations, consistent validation, abuse controls, and a
contract that the Flutter client can consume.

The initial team benefits from a strongly structured TypeScript application
whose module boundaries, dependency injection, tests, and generated database
types are understandable to another development team.

## Decision

The Version 1 business backend will use:

- Node.js with TypeScript;
- NestJS as the modular application and HTTP framework;
- Prisma ORM for type-safe PostgreSQL access and reviewed SQL migrations;
- PostgreSQL as the system of record; and
- REST/JSON under the versioned `/api/v1` prefix.

The backend lives at `apps/api`. Business modules must expose application
interfaces and must not share persistence details casually. Prisma remains an
infrastructure adapter rather than the domain model.

The authentication module uses Argon2id password hashes, short-lived signed
access tokens, and rotating opaque refresh tokens. Refresh tokens and email
verification codes are stored only as cryptographic hashes.

## Consequences

### Positive

- NestJS reinforces the modular-monolith boundaries already approved.
- TypeScript is shared across the API contract and backend implementation.
- Prisma provides explicit schema migrations and typed database queries.
- PostgreSQL transactions protect verification and session-rotation workflows.
- The application remains one primary deployment for Version 1.

### Trade-offs and risks

- Prisma-generated code is a build prerequisite.
- Native Argon2 packages require supported build artifacts for each deployment
  platform.
- An in-memory development rate-limit store does not coordinate multiple API
  instances; production scale-out requires a shared store.
- Framework and ORM upgrades require deliberate compatibility testing.

## Alternatives considered

- **TypeORM:** integrates closely with NestJS, but its entity model would more
  easily leak persistence concerns into feature code for this project.
- **A hosted authentication product:** reduces implementation work but creates
  early vendor coupling and does not remove the need for TOBY TV account and
  session policy.
- **Microservices:** rejected by ADR-001 for Version 1.

## Review conditions

Review this decision if supported deployment targets cannot run the selected
dependencies, Prisma materially obstructs required queries or migrations, or
measured operational needs trigger the extraction conditions in ADR-001.
