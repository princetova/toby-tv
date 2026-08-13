# Administrator API v1

All endpoints require a valid Firebase ID token followed by an active
administrator record resolved by NestJS from the verified Firebase UID. A role
or owner identifier supplied by Flutter is never accepted. Responses use
`Cache-Control: no-store`; authorization failures are generic `401` or `403`,
and the controller is rate limited.

## Endpoints

- `GET /admin/dashboard` returns role-safe summary counts.
- `GET /admin/catalogue` lists up to 100 titles and accepts `query`, `kind`, and
  `state` filters.
- `GET /admin/catalogue/:titleId` returns metadata and rights evidence.
- `PATCH /admin/catalogue/:titleId` edits bounded viewer metadata only. It does
  not accept playback credentials, administrator roles, or ownership fields.
- `POST /admin/catalogue/:titleId/rights-evidence` creates draft evidence.
- `PATCH /admin/rights-evidence/:evidenceId` edits only draft or rejected evidence.
- `POST /admin/catalogue/:titleId/submit-review` moves draft evidence and its title into review.
- `POST /admin/catalogue/:titleId/approve` and `/reject` require rights-review capability.
- `POST /admin/catalogue/:titleId/publish` requires approved, currently valid evidence.
- `POST /admin/catalogue/:titleId/unpublish` and `/archive` remove viewer availability.
- `GET /admin/catalogue/:titleId/audit` returns append-only history.

Every mutation and its audit event are written in the same database
transaction. There is intentionally no administrator-assignment endpoint, so a
viewer cannot self-promote and a compromised Flutter client cannot escalate a role.
