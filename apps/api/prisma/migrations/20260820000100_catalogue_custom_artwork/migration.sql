-- CreateEnum
CREATE TYPE "CatalogueArtworkType" AS ENUM ('POSTER', 'BACKDROP');

-- CreateTable
CREATE TABLE "catalogue_artwork" (
    "id" UUID NOT NULL,
    "title_id" UUID NOT NULL,
    "type" "CatalogueArtworkType" NOT NULL,
    "storage_key" VARCHAR(500) NOT NULL,
    "public_ref" VARCHAR(1000) NOT NULL,
    "mime_type" VARCHAR(50) NOT NULL,
    "width" INTEGER NOT NULL,
    "height" INTEGER NOT NULL,
    "file_size_bytes" INTEGER NOT NULL,
    "version" INTEGER NOT NULL DEFAULT 1,
    "uploaded_by_id" UUID NOT NULL,
    "uploaded_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(3) NOT NULL,

    CONSTRAINT "catalogue_artwork_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE UNIQUE INDEX "catalogue_artwork_title_id_type_key" ON "catalogue_artwork"("title_id", "type");

-- CreateIndex
CREATE INDEX "catalogue_artwork_uploaded_by_id_uploaded_at_idx" ON "catalogue_artwork"("uploaded_by_id", "uploaded_at" DESC);

-- AddForeignKey
ALTER TABLE "catalogue_artwork" ADD CONSTRAINT "catalogue_artwork_title_id_fkey" FOREIGN KEY ("title_id") REFERENCES "catalogue_titles"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "catalogue_artwork" ADD CONSTRAINT "catalogue_artwork_uploaded_by_id_fkey" FOREIGN KEY ("uploaded_by_id") REFERENCES "administrators"("id") ON DELETE RESTRICT ON UPDATE CASCADE;
