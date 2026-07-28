# ADR-001: Use a Modular Monolith for TOBY TV Version 1

## Status

Accepted for TOBY TV Version 1 planning.

## Context

TOBY TV must support a Flutter client, user authentication, a single profile per account, catalogue and episodic metadata, lists and viewing history, playback authorization, administration, and legally controlled media publication. The product also needs to be understandable, maintainable, and transferable to another development team.

Dividing the business platform into independently deployed microservices at the beginning would add distributed communication, service discovery, tracing, multiple deployment pipelines, cross-service data consistency, more complex local development, and additional operational cost. The initial product scale and team structure do not yet justify that burden.

Video transcoding is different from request-driven business logic. It is asynchronous, compute-intensive, potentially long-running, and benefits from independent scaling and retry behavior.

## Decision

The Version 1 business backend will be implemented as a **modular monolith**: one primary deployable backend application containing explicitly separated business modules with documented interfaces and ownership boundaries.

PostgreSQL will provide structured persistence. Modules must not bypass agreed boundaries merely because they share a deployment or database. Cross-module behavior should use clear application interfaces and transactions where appropriate.

Media processing may run as a **separate worker process or deployment**. The worker may consume queued jobs and report processing results, while the main business backend remains a modular monolith and retains authority over catalogue state, rights, publication, and playback eligibility.

## Reasons

- Faster and simpler Version 1 development and local setup.
- Straightforward transactions for closely related business workflows.
- Lower deployment and operational overhead.
- Easier end-to-end testing, debugging, observability, and handover.
- Explicit modules preserve useful boundaries without premature distribution.
- A separate media worker addresses the genuine scaling and reliability needs of transcoding.

## Consequences

### Positive

- One primary backend deployment and a simpler operational model.
- Shared tooling and consistent security and validation conventions.
- Reduced network and data-consistency failure modes between business modules.
- Clearer onboarding for a new development team.

### Trade-offs and risks

- Poor discipline could allow module boundaries to erode.
- The main backend may scale as a unit even when only one module is under load.
- Shared persistence can create coupling if ownership rules are not enforced.
- A failure in one module may affect the wider backend process.
- Future extraction may require schema, contract, and deployment migration work.

These risks will be managed through module-level ownership, dependency rules, tests, ADRs, observability, and regular architecture review.

## Future review conditions

Review this decision when evidence shows one or more of the following:

- a module requires substantially different and sustained scaling characteristics;
- release independence is repeatedly blocked by the shared deployment;
- fault isolation or availability requirements cannot be met within the monolith;
- regulatory, data-residency, security, or organizational boundaries require separation;
- team ownership makes independent lifecycle management valuable;
- technology requirements cannot be satisfied safely within the primary runtime; or
- measured operational benefits outweigh the cost of distributed systems.

Any extraction must be proposed in a new ADR and supported by measured needs, explicit contracts, a data-ownership plan, migration steps, observability, and rollback considerations.
