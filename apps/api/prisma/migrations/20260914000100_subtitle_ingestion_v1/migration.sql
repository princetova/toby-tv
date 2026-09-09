-- Additive subtitle/caption metadata for exact Mux-backed media ingestion jobs.
CREATE TYPE "CaptionTrackStatus" AS ENUM ('UPLOADING', 'PREPARING', 'READY', 'ERRORED');
CREATE TYPE "CaptionTrackSource" AS ENUM ('UPLOADED', 'GENERATED', 'TRANSLATED');

CREATE TABLE "caption_tracks" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "media_ingestion_job_id" UUID NOT NULL,
    "mux_asset_id" VARCHAR(255) NOT NULL,
    "mux_track_id" VARCHAR(255),
    "language_code" VARCHAR(16) NOT NULL,
    "display_label" VARCHAR(80) NOT NULL,
    "status" "CaptionTrackStatus" NOT NULL DEFAULT 'UPLOADING',
    "source" "CaptionTrackSource" NOT NULL DEFAULT 'UPLOADED',
    "pending_storage_key" VARCHAR(200),
    "mime_type" VARCHAR(40) NOT NULL,
    "file_size_bytes" INTEGER NOT NULL,
    "created_by_id" UUID NOT NULL,
    "created_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(3) NOT NULL,
    CONSTRAINT "caption_tracks_pkey" PRIMARY KEY ("id")
);

CREATE UNIQUE INDEX "caption_tracks_mux_track_id_key" ON "caption_tracks"("mux_track_id");
CREATE UNIQUE INDEX "caption_tracks_pending_storage_key_key" ON "caption_tracks"("pending_storage_key");
CREATE UNIQUE INDEX "caption_tracks_media_ingestion_job_id_language_code_key" ON "caption_tracks"("media_ingestion_job_id", "language_code");
CREATE INDEX "caption_tracks_media_ingestion_job_id_status_language_code_idx" ON "caption_tracks"("media_ingestion_job_id", "status", "language_code");
CREATE INDEX "caption_tracks_mux_asset_id_status_idx" ON "caption_tracks"("mux_asset_id", "status");
CREATE INDEX "caption_tracks_created_by_id_created_at_idx" ON "caption_tracks"("created_by_id", "created_at" DESC);

ALTER TABLE "caption_tracks" ADD CONSTRAINT "caption_tracks_media_ingestion_job_id_fkey" FOREIGN KEY ("media_ingestion_job_id") REFERENCES "media_ingestion_jobs"("id") ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "caption_tracks" ADD CONSTRAINT "caption_tracks_created_by_id_fkey" FOREIGN KEY ("created_by_id") REFERENCES "administrators"("id") ON DELETE RESTRICT ON UPDATE CASCADE;
