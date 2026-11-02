# Admin Comment Reports Review V1

## Boundary and existing infrastructure

This batch adds report review, not notifications, user bans, blocking, or messaging.
Only `SUPER_ADMIN` has the new `MODERATE_COMMENTS` capability. Every endpoint uses
the existing Firebase `AccessTokenGuard`, database-backed `AdminGuard`, service-side
capability check, no-store interceptor, and 30 requests/minute controller throttle.
The Flutter Admin entry/capability cache is not authorization.

The existing `CommentReport` schema is sufficient: `PENDING`, `REVIEWED`,
`DISMISSED`, `reviewedAt`, and a unique `(commentId, reportingProfileId)` membership.
The comment states remain `VISIBLE`, `DELETED`, and `MODERATED`. No schema change,
new migration, or migration deployment is required for this batch.

## API

- `GET /api/v1/admin/comment-reports?state=PENDING&limit=20&cursor=…`
- `POST /api/v1/admin/comment-reports/:commentId/dismiss`
- `POST /api/v1/admin/comment-reports/:commentId/hide`
- `POST /api/v1/admin/comment-reports/:commentId/restore`

Lists accept Pending, Reviewed, or Dismissed, default 20 groups and maximum 50.
One card represents one reported comment in the selected state, with its count,
distinct reasons, latest report date, movie name, safe author name/avatar, reply
indicator, and parent text when applicable. Reporter identity is deliberately not
returned. There are no emails, Firebase identifiers, internal author/account IDs,
or unrelated profile relations in the response. Comment IDs identify moderation
targets; they do not confer permission.

## Pagination and scale

A parameterized SQL aggregation groups the selected report state by comment before
applying the page limit. A single joined query selects only the page's comment,
title, author presentation, and optional parent. Cursor order is latest report date
descending, then comment UUID ascending; cursors bind the selected state. New
reports can move a group ahead of an existing cursor, so Refresh/reopening is the
normal way to reconcile newly arriving work. Flutter deduplicates overlapping cards.

The existing indexes cover report `(state, createdAt DESC, id)`, `(commentId, state)`,
and unique reporter/comment membership. Comment/profile/title primary keys support
the joins and row lock. No N+1 application-level lookups are introduced. Each page
uses two database statements: grouped context plus a count capped after 1001 pending
rows. The UI displays `1000+` when capped. Grouping still aggregates the selected
state's rows; latency should be measured on representative report volume before
claiming production scale. No live database query plan or load test was run.

## Moderation and audit

- Dismiss marks all currently pending reports for that comment `DISMISSED`, leaving
  its visibility unchanged.
- Hide changes a visible comment to `MODERATED` and marks its pending reports
  `REVIEWED`. An already hidden/deleted comment can still have pending reports resolved.
- Restore changes only `MODERATED` to `VISIBLE`. It does not reopen reviewed reports
  or restore an author's `DELETED` text.
- Actions require an existing reported comment. A row lock serializes decisions on
  that comment. State changes, related report updates, and audit insertion share one
  transaction. Identical repeated actions with no intervening changes create no extra
  audit event. Audit details contain only states/counts and necessary safe identifiers,
  never comment text or private authentication details.
- Audit events reuse `admin_audit_events`; the existing immutable update/delete
  trigger remains unchanged.

Normal viewer feed queries already exclude `MODERATED` comments. A moderated
top-level thread remains stored but is not listed; author-deleted tombstones keep
their existing behavior. A racing viewer mutation response is now also redacted to
`Comment unavailable`, without original author presentation or text. Already rendered
viewer data is not pushed away in realtime; the next authoritative fetch reconciles
it. Restore exposes retained text only through normal viewer visibility rules.

## Flutter behavior

Admin Dashboard exposes Reports only for a server-confirmed SUPER_ADMIN role. Opening
Reports fetches its own data; neither entering, leaving, nor moderating reloads the
dashboard, Movie Details, Home, or Comments. The screen offers expandable context,
confirmation dialogs, Pending/Reviewed/Dismissed filters, pagination, and Retry.
The bounded pending count lives in Reports, so ordinary startup/dashboard rendering
does not initiate a report-count request.

Mutations merge only after server confirmation. The affected pending card is removed
and the count updated; Restore updates the matching loaded card. A failed mutation
retains the previous card. Revalidation retains valid data on network failure but
clears all report metadata/actions after 401/403. Generation guards reject stale
pages; account/session changes reject old mutations. One moderation operation is
allowed at a time, with duplicate taps sharing that operation. Closing the route
does not publish into disposed state. No report data is persisted locally.

## Verification and physical acceptance

API report/admin/comment regressions: 59 passed; API typecheck passed. Flutter
admin/comments/public-profile regressions: 79 passed, one pre-existing ingestion
empty-state assertion failed. That untouched test expects `No draft titles...`,
while the committed panel already renders `No eligible titles...`; it does not
mount the dashboard or Reports. All 16 new Reports tests passed. Flutter analysis
reported no issues. Touched-file formatting, diff check, and focused secret and
merge-marker scans passed. The broader Flutter suite is not fully green until
that separate ingestion test expectation is reconciled.

Automated verification uses fake services/repositories and database delegates. It
does not apply migrations, submit real reports, moderate real comments, or execute
the grouped SQL against the development/production database. Live PostgreSQL query
execution and Android behavior require the following acceptance run:

1. Using two viewer accounts, report the same test comment for different reasons.
2. As SUPER_ADMIN, open Admin → Reports. Confirm one Pending card with both reasons,
   the correct count, movie/author, and parent context for a reported reply.
3. Dismiss the group; confirm it leaves Pending, appears in Dismissed, and the viewer
   comment remains visible after refresh. Reopen Reports to verify persistence.
4. Report another test comment, then Hide it. Confirm reports move to Reviewed and a
   fresh viewer Comments load no longer exposes the original text.
5. In Reviewed, Restore the moderated comment. Refresh viewer Comments and confirm
   visibility returns; author-deleted comments must never offer Restore.
6. Test more than 20 distinct reported comments: Load more must retain earlier cards
   without duplicates. Change filters and refresh while remaining on this screen.
7. Interrupt connectivity before an action; confirm the card is not falsely removed
   and Retry is usable. Verify unauthorized accounts cannot list or moderate reports.
8. Have an authorized operator inspect the append-only COMMENT audit events through
   existing safe audit tooling; do not print private environment values.

All implementation changes remain unstaged and uncommitted until separately approved.
