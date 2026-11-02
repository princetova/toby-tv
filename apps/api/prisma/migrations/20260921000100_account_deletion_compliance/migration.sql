-- Account deletion is a tombstone workflow so moderation relationships and
-- immutable administrator audit records keep their referential integrity.
ALTER TYPE "UserStatus" ADD VALUE IF NOT EXISTS 'DELETION_PENDING';
ALTER TYPE "UserStatus" ADD VALUE IF NOT EXISTS 'DELETED';

ALTER TABLE "users"
  ADD COLUMN "deletion_requested_at" TIMESTAMPTZ(3),
  ADD COLUMN "deleted_at" TIMESTAMPTZ(3);
