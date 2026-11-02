# Admin custom artwork API v1

Status: implementation ready; external object-storage provisioning required
before manual upload acceptance.

## Authorization and workflow

All endpoints require a verified Firebase identity and an active PostgreSQL
administrator with `SUPER_ADMIN` or `CONTENT_ADMIN`. Flutter never supplies or
controls the role. Admin responses retain the existing no-store policy.

1. `POST /api/v1/admin/catalogue/:titleId/artwork/:type/upload-session`
   accepts `mimeType` and `fileSizeBytes` and returns short-lived upload
   authorization. `type` is `POSTER` or `BACKDROP`.
2. Flutter uploads the selected bytes directly to the configured S3-compatible
   store using exactly the returned required headers.
3. `POST /api/v1/admin/catalogue/:titleId/artwork/:type/complete` accepts only
   the scoped `storageKey`. NestJS checks stored size, declared MIME, magic
   bytes, and decoded dimensions before attaching it.
4. `DELETE /api/v1/admin/catalogue/:titleId/artwork/:type` removes only the
   active database reference. It deliberately retains the remote object until
   a reviewed cleanup policy exists.

JPEG, PNG, and WebP are supported up to 10 MiB by default. SVG, executable,
malformed, mismatched, empty, and oversized files fail closed. Upload URLs,
credentials, signed media URLs, and binary content are never persisted or
logged.

## Presentation, fallback, and caching

- Poster: approximately 2:3 portrait; recommended around 1000 x 1500. Used for
  cards, categories, Search, My List, Recently Added, and recommendation rails.
- Backdrop: approximately 16:9 landscape; recommended around 1920 x 1080. Used
  for Home/detail heroes and other wide surfaces.

Dimensions are recorded as guidance; a valid image is not rejected solely for
an imperfect ratio. Poster and backdrop resolve independently:

1. versioned custom artwork HTTPS reference;
2. short-lived signed Mux generated thumbnail;
3. neutral branded TOBY TV fallback.

Replacing artwork increments its reference version so an authenticated reload
bypasses stale caches. Removing custom artwork restores the fallback chain.

## Audit and provisioning

Immutable title audit events record upload, replacement, and removal separately
for poster and backdrop. Details contain type, dimensions, version, and the
remote-object-retained decision only—never keys, temporary URLs, or secrets.

One S3-compatible bucket/CDN must be provisioned with CORS allowing the TOBY TV
admin Web origin to perform authorized `PUT` requests. Its public HTTPS base
must serve only the catalogue artwork prefix. Add the resulting endpoint,
region, bucket, credentials, and public base only to the ignored API environment
file; never place them in Flutter or Git.
