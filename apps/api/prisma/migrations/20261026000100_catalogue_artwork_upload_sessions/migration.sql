CREATE TABLE "catalogue_artwork_uploads" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "title_id" UUID NOT NULL,
    "type" "CatalogueArtworkType" NOT NULL,
    "storage_key" VARCHAR(500) NOT NULL,
    "mime_type" VARCHAR(50) NOT NULL,
    "file_size_bytes" INTEGER NOT NULL,
    "created_by_id" UUID NOT NULL,
    "created_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "expires_at" TIMESTAMPTZ(3) NOT NULL,
    "completed_at" TIMESTAMPTZ(3),
    "invalidated_at" TIMESTAMPTZ(3),
    CONSTRAINT "catalogue_artwork_uploads_pkey" PRIMARY KEY ("id")
);

CREATE UNIQUE INDEX "catalogue_artwork_uploads_storage_key_key"
  ON "catalogue_artwork_uploads"("storage_key");
CREATE INDEX "catalogue_artwork_uploads_title_id_type_created_at_idx"
  ON "catalogue_artwork_uploads"("title_id", "type", "created_at" DESC);
CREATE INDEX "catalogue_artwork_uploads_expires_at_idx"
  ON "catalogue_artwork_uploads"("expires_at");

ALTER TABLE "catalogue_artwork_uploads"
  ADD CONSTRAINT "catalogue_artwork_uploads_title_id_fkey"
  FOREIGN KEY ("title_id") REFERENCES "catalogue_titles"("id")
  ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "catalogue_artwork_uploads"
  ADD CONSTRAINT "catalogue_artwork_uploads_created_by_id_fkey"
  FOREIGN KEY ("created_by_id") REFERENCES "administrators"("id")
  ON DELETE RESTRICT ON UPDATE CASCADE;
