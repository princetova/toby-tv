# Database Documentation

This directory contains the reviewed PostgreSQL designs implemented milestone
by milestone for TOBY TV.

## Planned contents

- conceptual and logical data models;
- entity ownership by backend module;
- tables, columns, types, keys, constraints, and indexes;
- migration, rollback, seed-data, and test-data conventions;
- backup, restoration, retention, and deletion procedures;
- privacy classification and audit requirements; and
- data lifecycle rules for catalogue, rights, viewing activity, and publication.

## Required invariants

- An account represents one user.
- An account has no more than one viewing profile.
- Movies, series, seasons, and episodes have clear relationships and publication states.
- Content availability must be traceable to documented authorization or approval.
- Video binaries are stored outside PostgreSQL; the database stores controlled metadata and references.
- Module ownership and database constraints must protect critical business rules.

Detailed schemas are added only after review during the relevant implementation
milestone.

Implemented designs:

- [Authentication database](authentication.md)
- [Catalogue database](catalogue.md)
- [Discovery, My List and progress database](discovery.md)
- [Protected playback database](protected-playback.md)
- [Administrator, rights and audit database](admin-rights-audit.md)
