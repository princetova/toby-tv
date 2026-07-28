# Project Handover

This directory provides the entry point for handing TOBY TV to another developer or team.

## Current state

The repository is at the v0.0.1 planning milestone. Production coding has not started. The current artifacts define product rules, high-level architecture, governance, roadmap, security expectations, and documentation placeholders.

## Recommended reading order

1. [`README.md`](../../README.md)
2. [`ARCHITECTURE.md`](../../ARCHITECTURE.md)
3. [`docs/adr/ADR-001-modular-monolith.md`](../adr/ADR-001-modular-monolith.md)
4. [`ROADMAP.md`](../../ROADMAP.md)
5. [`docs/versions/v0.0.1-planning.md`](../versions/v0.0.1-planning.md)
6. [`CONTRIBUTING.md`](../../CONTRIBUTING.md)
7. [`SECURITY.md`](../../SECURITY.md)

## Rules a receiving team must preserve

- One account belongs to one user and has one viewing profile.
- There is no multiple-profile experience.
- Only legally licensed, authorized, or approved content may be published.
- The Version 1 business backend is a modular monolith unless a later accepted ADR changes that decision.
- Media processing may be an independently deployed worker.
- Secrets and licensed media must not be committed.
- Documentation, tests, and operational guidance are part of each feature.

## Future handover additions

Later milestones should add environment setup, dependency versions, system owners, deployment and rollback procedures, service and data inventories, operational dashboards, backup and recovery tests, incident contacts, known risks, open decisions, and release checklists.
