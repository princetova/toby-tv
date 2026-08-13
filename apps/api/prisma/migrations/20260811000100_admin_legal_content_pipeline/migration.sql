-- Expand the catalogue lifecycle without removing or rewriting existing states.
ALTER TYPE "PublicationState" ADD VALUE IF NOT EXISTS 'IN_REVIEW';
ALTER TYPE "PublicationState" ADD VALUE IF NOT EXISTS 'APPROVED';
ALTER TYPE "PublicationState" ADD VALUE IF NOT EXISTS 'UNPUBLISHED';

CREATE TYPE "AdministratorRole" AS ENUM (
  'SUPER_ADMIN',
  'CONTENT_ADMIN',
  'RIGHTS_REVIEWER'
);

CREATE TYPE "RightsReviewStatus" AS ENUM (
  'DRAFT',
  'SUBMITTED',
  'APPROVED',
  'REJECTED'
);

CREATE TABLE "administrators" (
  "id" UUID NOT NULL DEFAULT gen_random_uuid(),
  "user_id" UUID NOT NULL,
  "role" "AdministratorRole" NOT NULL,
  "active" BOOLEAN NOT NULL DEFAULT TRUE,
  "created_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updated_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "administrators_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "administrators_user_id_key" UNIQUE ("user_id"),
  CONSTRAINT "administrators_user_id_fkey" FOREIGN KEY ("user_id")
    REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE CASCADE
);

CREATE INDEX "administrators_active_role_idx"
ON "administrators"("active", "role");

CREATE TABLE "rights_evidence" (
  "id" UUID NOT NULL DEFAULT gen_random_uuid(),
  "title_id" UUID NOT NULL,
  "licensor" VARCHAR(200) NOT NULL,
  "licence_type" VARCHAR(160) NOT NULL,
  "permitted_territories" TEXT[] NOT NULL DEFAULT ARRAY[]::TEXT[],
  "valid_from" TIMESTAMPTZ(3) NOT NULL,
  "valid_until" TIMESTAMPTZ(3),
  "evidence_ref" VARCHAR(500) NOT NULL,
  "notes" TEXT,
  "review_status" "RightsReviewStatus" NOT NULL DEFAULT 'DRAFT',
  "created_by_id" UUID,
  "reviewed_by_id" UUID,
  "reviewed_at" TIMESTAMPTZ(3),
  "created_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updated_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "rights_evidence_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "rights_evidence_valid_window_check"
    CHECK ("valid_until" IS NULL OR "valid_until" > "valid_from"),
  CONSTRAINT "rights_evidence_title_id_fkey" FOREIGN KEY ("title_id")
    REFERENCES "catalogue_titles"("id") ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT "rights_evidence_created_by_id_fkey" FOREIGN KEY ("created_by_id")
    REFERENCES "administrators"("id") ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT "rights_evidence_reviewed_by_id_fkey" FOREIGN KEY ("reviewed_by_id")
    REFERENCES "administrators"("id") ON DELETE RESTRICT ON UPDATE CASCADE
);

CREATE INDEX "rights_evidence_title_id_review_status_valid_from_valid_until_idx"
ON "rights_evidence"("title_id", "review_status", "valid_from", "valid_until");

CREATE INDEX "rights_evidence_review_status_updated_at_idx"
ON "rights_evidence"("review_status", "updated_at" DESC);

CREATE TABLE "admin_audit_events" (
  "id" UUID NOT NULL DEFAULT gen_random_uuid(),
  "actor_admin_id" UUID NOT NULL,
  "action" VARCHAR(80) NOT NULL,
  "entity_type" VARCHAR(80) NOT NULL,
  "entity_id" UUID NOT NULL,
  "details" JSONB NOT NULL,
  "created_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "admin_audit_events_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "admin_audit_events_actor_admin_id_fkey" FOREIGN KEY ("actor_admin_id")
    REFERENCES "administrators"("id") ON DELETE RESTRICT ON UPDATE CASCADE
);

CREATE INDEX "admin_audit_events_entity_type_entity_id_created_at_idx"
ON "admin_audit_events"("entity_type", "entity_id", "created_at" DESC);

CREATE INDEX "admin_audit_events_actor_admin_id_created_at_idx"
ON "admin_audit_events"("actor_admin_id", "created_at" DESC);

-- Preserve the already-reviewed CC-licensed demonstration title while all
-- other titles fail closed until an administrator approves evidence.
INSERT INTO "rights_evidence" (
  "title_id",
  "licensor",
  "licence_type",
  "permitted_territories",
  "valid_from",
  "valid_until",
  "evidence_ref",
  "notes",
  "review_status",
  "reviewed_at"
)
SELECT
  "id",
  'Blender Foundation',
  "licence_name",
  ARRAY['WORLDWIDE']::TEXT[],
  COALESCE("available_from", "created_at"),
  "available_until",
  "rights_source_url",
  'Imported from the manually verified v0.5 CC-licensed demonstration record.',
  'APPROVED',
  CURRENT_TIMESTAMP
FROM "catalogue_titles"
WHERE "slug" = 'big-buck-bunny'
  AND "licence_name" IS NOT NULL
  AND "rights_source_url" IS NOT NULL
  AND NOT EXISTS (
    SELECT 1 FROM "rights_evidence" evidence
    WHERE evidence."title_id" = "catalogue_titles"."id"
  );

-- Audit history is append-only even if future application code regresses.
CREATE FUNCTION prevent_admin_audit_event_mutation()
RETURNS trigger AS $$
BEGIN
  RAISE EXCEPTION 'admin audit events are immutable';
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER admin_audit_events_immutable
BEFORE UPDATE OR DELETE ON "admin_audit_events"
FOR EACH ROW EXECUTE FUNCTION prevent_admin_audit_event_mutation();
