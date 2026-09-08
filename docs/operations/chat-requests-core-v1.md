# Chat Requests Core V1

Stage: implemented for review; migration **not applied**. No messaging permission
may be inferred from a Flutter button or cached relationship response.

## Identity and data boundary

Uses the existing Firebase guard, verified ACTIVE server account, ViewingProfile,
and stable opaque publicProfileId. The client supplies only a recipient public ID
or opaque request ID. Service responses contain public presentation, relationship
state and (only while pending) a request ID. No account IDs, profile database IDs,
Firebase identifiers, email, or credentials are returned.

One `chat_requests` row represents an unordered profile pair. Its ACCEPTED state
is the durable connection; a separate connection table is unnecessary for V1.
`ChatRequestService.hasAcceptedConnection` checks both currently available
profiles and the indexed pair on the server, as the foundation for later messaging.
No message/conversation endpoints exist in this batch.

The additive migration `20260903000200_chat_requests_core` creates one enum/table,
two foreign keys, an unordered-pair CHECK, unique pair/request indexes, and
recipient/status/newest plus sender/status/newest indexes. UUID pair columns must
equal LEAST/GREATEST of the actual sender/recipient, preventing directional duplicates.
Existing rows/tables are not modified. The earlier avatar migration remains separate.

## API (under /api/v1)

| Method | Path | Purpose |
| --- | --- | --- |
| GET | /chat-requests/relationships/:publicProfileId | SELF/NONE/OUTGOING_PENDING/INCOMING_PENDING/CONNECTED |
| POST | /chat-requests | Send; body contains recipientPublicProfileId only |
| GET | /chat-requests/incoming | Pending requests; cursor and limit |
| POST | /chat-requests/:requestId/accept | Recipient only |
| POST | /chat-requests/:requestId/decline | Recipient only |
| POST | /chat-requests/:requestId/cancel | Sender only |

All routes require Firebase authentication and return no-store responses. Global
strict DTO validation rejects client-supplied ownership/status fields.

PENDING can become ACCEPTED, DECLINED or CANCELLED. Accepted pairs cannot resend.
Sender-cancelled pairs may resend immediately; recipient-declined pairs retain
the 60-second cooldown. A fresh request ID
prevents stale actions from affecting a later cycle. No unlimited history is loaded
or accumulated per pair. Simultaneous sends share the unique pair (the losing
direction becomes INCOMING_PENDING, never automatic acceptance). Conditional
single-statement updates permit only one competing transition. Same-action
retries are idempotent; conflicting/stale actions receive safe 409/404 errors.

Throttling reuses the existing NestJS global throttler: send 5/minute, cancel
10/minute, accept/decline 20/minute; reads retain the existing 60/minute default.
The pair cooldown is database-backed. The existing throttler's in-memory/IP
tracking must be reviewed before multi-instance deployment or a shared-IP event;
this batch does not change the global rate-limit architecture.

## Reads and Flutter state

Incoming defaults to 20, maximum 50, plus one look-ahead row. Newest-first keyset
pagination uses createdAt/requestId; cursors are scoped to the viewer's public ID.
Sender presentation comes from bounded relation selects, not per-row profile calls.
Indexes support the expected approximately 1,000-user workload; no load test or
live-database race test has been performed.

More exposes Chat Requests without eagerly loading it. Public Profile fetches its
relationship only when opened; Comments still renders authors without relationship
or public-profile lookups for each row. Self profiles have no social CTA.

One auto-disposed, account/profile-scoped Riverpod controller shares in-flight
operations and confirmed relationship/list merges across these two screens. Valid
data remains visible during refresh/pagination. Mutation/version/generation guards
reject stale responses and previous-owner completions. No Home, Comments, My List,
Catalogue, download or profile-wide invalidation is performed. Server confirmation
is required for every mutation; offline failure never fabricates pending/connected.
Reopen or use Refresh for cross-device reconciliation; there is no realtime sync.

## Acceptance after separately authorized migration deployment

1. Use two verified development accounts with active profiles. Open B from a
   comment as A: avatar/name remains visible while relationship loads. Tap Send
   once, including a rapid-repeat test: one Pending request should result.
2. As B, More > Chat Requests shows A's current safe avatar/name. Open A and Back:
   keep list position/content; no Comments reload. Accept, then refresh A's profile:
   both sides show Connected, with no Message button.
3. On another pair, Decline; it disappears and cannot subsequently be accepted.
   Test sender Cancel, and recipient Refresh removes that pending item.
4. Verify immediate resend after sender cancellation, and the 60-second cooldown
   after recipient decline. A prior request ID
   must never accept the new cycle. Test simultaneous A/B sends on a fresh pair.
5. Open your own profile: no social CTA. Sign out/switch account while a request
   is pending: no old account's list/state may appear.
6. With multiple fixtures, Load more must retain existing rows without duplicates.
   Test offline Send/Accept/Decline/Cancel: clear error, unchanged confirmed state.
7. Rename/change avatar using existing Manage Profile, then fetch incoming on the
   other device: current presentation appears. No notifications/presence expected.

Automated verification uses fake repositories/transports and SQL/Prisma contract
checks only. No live requests, migrations, or external-resource modifications are
part of implementation verification. Physical Android acceptance remains required.

## Verification recorded for this batch

- Prisma validation and client generation: passed; no migration application.
- API typecheck: passed. Focused request/profile/comment/avatar tests: 74 passed.
- Flutter request/profile/comment/avatar/lazy-shell/Movie Details tests: 98 passed.
- Flutter analyze --no-pub: no issues. Touched-file Dart/TypeScript formatting done.
- Diff whitespace, merge markers, credentials, private-key, JWT, signed-URL and
  logging scans: passed. No tracked private .env files found.
- The 18 pre-existing avatar files outside schema retained their original hashes;
  removing only the new chat declarations from schema reproduces its original hash.
- Everything remains unstaged. No resources, migrations, or Git history changed.

## Files in this batch only (24)

Existing files extended:

- apps/api/prisma/schema.prisma (chat declarations only; avatar additions preserved)
- apps/api/src/app.module.ts
- apps/mobile/lib/features/profile/presentation/public_profile_screen.dart
- apps/mobile/lib/features/profile/presentation/more_sheet.dart
- apps/mobile/lib/features/profile/presentation/profile_app_shell.dart
- apps/mobile/test/features/profile/public_profile_test.dart
- apps/mobile/test/features/comments/movie_comments_section_test.dart

New files:

- apps/api/prisma/migrations/20260903000200_chat_requests_core/migration.sql
- apps/api/src/chat-requests/chat-request.models.ts
- apps/api/src/chat-requests/chat-request.service.ts
- apps/api/src/chat-requests/prisma-chat-request.store.ts
- apps/api/src/chat-requests/chat-request.controller.ts
- apps/api/src/chat-requests/chat-requests.module.ts
- apps/api/test/chat-request.service.spec.ts
- apps/mobile/lib/features/chat_requests/domain/chat_request_models.dart
- apps/mobile/lib/features/chat_requests/data/chat_request_repository.dart
- apps/mobile/lib/features/chat_requests/application/chat_request_controller.dart
- apps/mobile/lib/features/chat_requests/presentation/chat_relationship_actions.dart
- apps/mobile/lib/features/chat_requests/presentation/chat_requests_screen.dart
- apps/mobile/test/features/chat_requests/chat_request_test_repository.dart
- apps/mobile/test/features/chat_requests/chat_request_repository_test.dart
- apps/mobile/test/features/chat_requests/chat_request_controller_test.dart
- apps/mobile/test/features/chat_requests/chat_requests_screen_test.dart
- docs/operations/chat-requests-core-v1.md
