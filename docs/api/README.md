# API Documentation

This directory contains the versioned TOBY TV API contracts and conventions
implemented through reviewed milestones.

## Planned contents

- API versioning and compatibility policy;
- authentication and authorization requirements;
- request and response schemas;
- validation and consistent error formats;
- pagination, filtering, sorting, and search conventions;
- idempotency and concurrency behavior;
- rate limits and abuse protections;
- playback-authorization contracts;
- administrative API boundaries; and
- generated or reviewed OpenAPI documentation.

Contracts must distinguish viewer, administrator, worker, and internal responsibilities. Clients may request operations, but trusted backend rules remain authoritative for account access, publication, content rights, and playback eligibility.

Implemented contracts:

- [Authentication API v1](authentication-v1.md)
- [Catalogue API v1](catalogue-v1.md)
- [Discovery, My List and progress API v1](discovery-v1.md)
- [Playback API v1](playback-v1.md)
- [Administrator API v1](admin-v1.md)
