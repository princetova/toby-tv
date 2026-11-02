-- Add a stable, opaque public identity for authenticated in-app profiles.
-- Existing relational profile IDs and private account fields remain private.
ALTER TABLE "viewing_profiles"
ADD COLUMN "public_id" UUID NOT NULL DEFAULT gen_random_uuid(),
ADD COLUMN "public_bio" VARCHAR(200);

CREATE UNIQUE INDEX "viewing_profiles_public_id_key"
ON "viewing_profiles"("public_id");
