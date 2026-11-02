# Profile identity and avatars V1

## Canonical identity

The existing ViewingProfile remains canonical: name, avatarKey (the existing API
field for a public avatar reference), publicBio, and stable publicId. Neither
Firebase account names nor comment snapshots are a second source of profile identity.
Comments/replies already join current profile presentation in bounded queries;
this feature adds no per-comment public-profile calls.

## Upload contract

- `POST /api/v1/profile/avatar/uploads`: JPEG/PNG/WebP MIME and byte length only.
  Returns uploadId, a three-minute PUT authorization, Content-Type, and expiry.
  Requires a verified Firebase identity and an active server-resolved profile.
- Flutter selects a file with the existing native file picker. JPEG, PNG, WebP
  only; HEIC is rejected. Input limit: 20 MiB, 12,000 pixels per side, 48 MP.
  Decode at no more than 512 pixels per side, preserve aspect ratio, and encode
  one PNG frame with no source metadata. Output limit: 2 MiB. No dependency added.
- PUT goes directly to the existing R2 gateway, never through NestJS. For avatars
  the signature binds Content-Length and Content-Type. Flutter supplies Content-Type; the HTTP
  client/browser supplies Content-Length. Existing artwork upload behavior is unchanged.
- `POST /api/v1/profile/avatar/uploads/:uploadId/complete`: resolve the current
  owner, inspect MIME/signature/dimensions/actual size, and copy the inspected ETag
  to a distinct delivery object. Only then atomically consume the session and
  update the owner's avatar reference. Public responses contain only the normal
  profile presentation, not internal storage keys or upload records.
- `DELETE /api/v1/profile/avatar`: clear the reference and invalidate outstanding
  sessions for this profile. No physical media deletion occurs.

Limits: create 6/minute, complete 12/minute, remove 10/minute, using existing API
throttling. Normal profile create/update no longer accept a caller-set avatarKey.

## Storage and caching

Pending objects: `profile-avatars/pending/<random UUID>.<extension>`.
Delivery objects: `profile-avatars/<different random UUID>.<extension>`.
There are no account identifiers in object names. Delivery is through the existing
configured HTTPS R2/CDN public base, not an API proxy. A replacement always has a
new effective URL. A presigned PUT cannot overwrite the confirmed delivery object.
Inspection and copy are ETag-bound to avoid replacement between validation and copy.

Use the existing R2 permissions, endpoint and bucket. The credentials must permit
Head/Get/Put and same-bucket CopyObject. Web CORS still needs the actual app origin,
PUT, and Content-Type; no wildcard headers or credential changes are prescribed.

Old and abandoned objects are intentionally retained. A separately reviewed
garbage-collection policy is future work: expire pending objects after upload
authorization expiry, and retain any delivery key still referenced by a profile.
The upload ledger also needs an operational retention policy. No cleanup runs here.

## Online/offline freshness

Matching cached identity can render immediately, followed by one deduplicated
profile revalidation. Cached ID/name/public ID/bio and a finalized public avatar
reference persist locally. No signed upload URL, token, password or image bytes
are persisted by this feature. A cold offline image cache may display initials;
offline avatar bitmap persistence is not implemented.

Connectivity restoration uses the existing authentication revalidation before
updating an offline-restored profile. Network failures preserve usable cached
presentation; explicit server 401/403/404 does not silently retain it indefinitely.
Account changes invalidate the profile state; late writes cannot populate another
account's local presentation. Offline name/photo/bio mutations are rejected.

Confirmed edits update the current profile and only its public-profile family.
Other public profiles retain their existing two-minute policy. Comments update
author presentation on their next normal fetch; no Home/Comments/My List invalidation.

## Migration and validation boundary

`20260903000100_profile_avatar_uploads` widens avatar_key to VARCHAR(2048), adds an
owner-linked upload ledger, a unique storage-key index, profile/expiry index, and
size/MIME constraints. No existing data is deleted. Migration application requires
separate authorization; implementation verification must not deploy it.

Automated tests use fake API/storage/image fixtures only. They do not establish
real R2 permissions, mobile picker behavior, CDN delivery, or production migration
state. Header inspection is bounded structural image validation, not malware
scanning or a full server-side image decoder.

## Android acceptance (after separately approved migration deployment)

1. Sign in as a verified development account; open Manage Profile.
2. Pick a JPEG/PNG/WebP; inspect preview; cancel/back and confirm nothing was saved.
3. Pick again, change name/bio, Save once. Confirm pending feedback then current photo.
4. Open your public profile from a comment; inspect name/photo/bio. Newly fetched
   comments/replies should match without one profile request per comment.
5. Replace with a visibly different photo; confirm it changes immediately. Kill
   and restart online, then sign out/in; verify current identity.
6. Remove photo and Save; check initials, public profile, and a fresh comment load.
7. Interrupt connectivity during upload; confirm previous server avatar is retained
   and retry works. A completion response lost after server success is reconciled
   on the next profile fetch; do not infer that every timeout means no server write.
8. Restart in airplane mode: matching cached profile and owned downloads remain
   available. Editing must fail honestly. Restore connectivity and check freshness.
9. Switch accounts: confirm no late avatar operation, cached profile, or offline
   download presentation is inherited by the other account.

## Change inventory

API/schema (12 files):

- apps/api/prisma/schema.prisma
- apps/api/prisma/migrations/20260903000100_profile_avatar_uploads/migration.sql
- apps/api/src/admin/domain/artwork-storage.port.ts
- apps/api/src/admin/infrastructure/s3-artwork.storage.ts
- apps/api/src/profile/application/profile.service.ts
- apps/api/src/profile/application/profile-avatar.service.ts
- apps/api/src/profile/presentation/profile.dto.ts
- apps/api/src/profile/presentation/profile-avatar.controller.ts
- apps/api/src/profile/profile.module.ts
- apps/api/test/profile.service.spec.ts
- apps/api/test/profile-avatar.service.spec.ts
- apps/api/test/s3-artwork.storage.spec.ts

Flutter (6 files):

- apps/mobile/lib/features/product/application/offline_session_cache.dart
- apps/mobile/lib/features/profile/application/viewing_profile_controller.dart
- apps/mobile/lib/features/profile/data/profile_avatar_upload.dart
- apps/mobile/lib/features/profile/presentation/manage_profile_screen.dart
- apps/mobile/test/features/product/offline_session_cache_test.dart
- apps/mobile/test/features/profile/profile_avatar_test.dart

Documentation: this file (docs/operations/profile-avatars-v1.md).
