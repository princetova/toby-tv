-- Additive: retain all existing profile references and add upload authorization metadata.
ALTER TABLE "viewing_profiles" ALTER COLUMN "avatar_key" TYPE VARCHAR(2048);

CREATE TABLE "profile_avatar_uploads" (
    "id" UUID NOT NULL,
    "profile_id" UUID NOT NULL,
    "storage_key" VARCHAR(160) NOT NULL,
    "mime_type" VARCHAR(32) NOT NULL,
    "file_size_bytes" INTEGER NOT NULL,
    "created_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "expires_at" TIMESTAMPTZ(3) NOT NULL,
    "completed_at" TIMESTAMPTZ(3),
    CONSTRAINT "profile_avatar_uploads_pkey" PRIMARY KEY ("id"),
    CONSTRAINT "profile_avatar_uploads_size_check" CHECK ("file_size_bytes" BETWEEN 1 AND 2097152),
    CONSTRAINT "profile_avatar_uploads_mime_check" CHECK ("mime_type" IN ('image/jpeg', 'image/png', 'image/webp'))
);
CREATE UNIQUE INDEX "profile_avatar_uploads_storage_key_key" ON "profile_avatar_uploads"("storage_key");
CREATE INDEX "profile_avatar_uploads_profile_id_expires_at_idx" ON "profile_avatar_uploads"("profile_id", "expires_at");
ALTER TABLE "profile_avatar_uploads" ADD CONSTRAINT "profile_avatar_uploads_profile_id_fkey"
FOREIGN KEY ("profile_id") REFERENCES "viewing_profiles"("id") ON DELETE CASCADE ON UPDATE CASCADE;
