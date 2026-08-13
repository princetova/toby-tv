# Administrator, Rights and Audit Database

`administrators` links one server-owned role to an existing Firebase-backed
TOBY TV user. Active account, verified email, active administrator status and
role capabilities are checked by NestJS for every administrative request.

`rights_evidence` belongs to a catalogue title and stores licensor or
rightsholder, licence type, territory codes, validity dates, a private evidence
reference, bounded notes, review state, reviewer relations and timestamps. The
table stores references and review metadata only—never copyrighted video
binaries or secret legal documents.

`admin_audit_events` records actor, action, entity, safe structured details and
creation time. Application code exposes no update or delete operation, and a
PostgreSQL trigger rejects every `UPDATE` or `DELETE`, making the history
append-only at the database boundary.

Viewer catalogue, discovery and playback queries require all of:

1. title lifecycle state `PUBLISHED`;
2. the title availability window to contain the current server time; and
3. at least one `APPROVED` rights-evidence row whose validity window contains
   the current server time.

Missing, rejected, future or expired evidence therefore fails closed. The
additive migration imports a single approved evidence row only for the
previously reviewed CC BY 3.0 Big Buck Bunny demonstration; unrelated titles
remain unavailable until reviewed.
