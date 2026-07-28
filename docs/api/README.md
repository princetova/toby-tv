# API Documentation

This directory will contain TOBY TV API contracts and conventions. No production endpoint is implemented or promised by v0.0.1.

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
