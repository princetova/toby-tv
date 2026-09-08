# Notification Center V1

## Scope and ownership

Notifications are persistent, in-app records scoped to the server-resolved active
`ViewingProfile`. Flutter uses the profile ID only as an in-memory Riverpod family
key; every API independently resolves the recipient from the verified Firebase
identity. No feed is cached on disk and no token, signed URL, email, Firebase UID,
or internal actor ID is returned in notification presentation.

V1 types are chat request received/accepted, comment reply/like, and system
announcement. Push delivery, FCM device tokens, messaging, presence, blocking,
and background notification permission are out of scope.

## Event creation and deduplication

Chat request creation/restart, acceptance, comment reply, and comment like insert
their notification in the same Prisma transaction as the confirmed domain write.
Keys based on the request/reply or actor-plus-comment prevent retries and rapid
like operations from generating duplicate notification rows. Self replies and
self likes do not create notifications. A later unlike/re-like keeps the original
like notification rather than generating recurring alerts.

Cancelling or declining a request marks its received-request notification read.
Feed presentation also derives actionability from the current request/comment
state, so a stale notification cannot perform a stale Accept. Accepted-request
notifications open the actor's current Public Profile; incoming requests open the
existing Chat Requests screen. Comment events open Movie Details and its Comments
section. V1 does not yet scroll to an exact comment.

## APIs

- `GET /api/v1/notifications?limit=20&cursor=...`
- `GET /api/v1/notifications/unread-count`
- `POST /api/v1/notifications/:notificationId/read`
- `POST /api/v1/notifications/read-all`
- `POST /api/v1/admin/announcements` (SUPER_ADMIN only)

The feed is newest-first cursor pagination, defaults to 20, and caps at 50.
Cursors are bound to the recipient's opaque public profile identifier. Mark-one
uses recipient-qualified `updateMany`; another profile receives a generic 404.
Mark-all only updates unread records owned by the resolved profile.

## Announcements and scale

System announcements are materialized per active profile. The server performs one
bounded active-profile ID read and one batched `createMany`, not one network/API
request per viewer. This is simple and auditable for roughly 1,000 profiles. The
same transaction appends an immutable admin audit event. A future larger-scale
version can move announcements to shared rows plus recipient read-state without
changing the Flutter feed contract.

Indexes cover recipient/creation feed order, recipient/unread lookup, the unique
deduplication key, actor lookup, and referenced comment/chat request. Feed rows
join current safe actor presentation in the bounded query; they do not call the
Public Profile endpoint per item. If an actor disappears, generic stored wording
keeps history understandable. Deleted/moderated comments and cancelled requests
become non-actionable without leaking deleted text.

History is paginated but not automatically deleted in V1. Before materially larger
usage, adopt an approved retention/archive policy (for example, archive read social
notifications after 12 months while retaining important account announcements).
No cleanup worker is introduced by this milestone.

## Manual acceptance

1. Deploy the reviewed additive migration separately before starting the updated API.
2. As A, send B a chat request; B should receive one unread item and badge increment.
3. Cancel it; B's old item must be read/non-actionable. Resend; B receives one new item.
4. As B, accept; A receives one accepted notification opening B's Connected profile.
5. Reply to and like another profile's comment; confirm one notification per event,
   no self-event, and no duplicate like alert from rapid taps or unlike/re-like.
6. Open Home and verify 0/no badge, 1, 99, and `99+`; Home catalogue remains usable
   if the count endpoint is unavailable.
7. Mark one and Mark all read; verify the badge changes without a Home feed reload.
8. Switch accounts/profiles during a delayed request; no prior feed/count may appear.
9. As SUPER_ADMIN publish an announcement; normal accounts must receive it but cannot
   access the publishing endpoint or Admin action.
10. Verify pagination, offline/error Retry, moderated comments, unavailable actors,
    and unavailable movies fail safely.

The migration is created but must not be applied during implementation review.
