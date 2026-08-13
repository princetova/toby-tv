-- Add secure direct-upload ingestion state without deleting or rewriting any
-- existing catalogue, playback, rights, asset, or administrator data.
CREATE TYPE "MediaIngestionState" AS ENUM (
  'CREATED',
  'UPLOADING',
  'PROCESSING',
  'READY',
  'FAILED',
  'CANCELLED'
);

CREATE TABLE "media_ingestion_jobs" (
  "id" UUID NOT NULL DEFAULT gen_random_uuid(),
  "title_id" UUID NOT NULL,
  "created_by_id" UUID NOT NULL,
  "state" "MediaIngestionState" NOT NULL DEFAULT 'CREATED',
  "mux_upload_id" VARCHAR(255),
  "mux_asset_id" VARCHAR(255),
  "protected_playback_ref" VARCHAR(255),
  "upload_url_expires_at" TIMESTAMPTZ(3),
  "last_error_code" VARCHAR(120),
  "last_error_message" VARCHAR(500),
  "upload_started_at" TIMESTAMPTZ(3),
  "processing_at" TIMESTAMPTZ(3),
  "ready_at" TIMESTAMPTZ(3),
  "failed_at" TIMESTAMPTZ(3),
  "cancelled_at" TIMESTAMPTZ(3),
  "created_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updated_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "media_ingestion_jobs_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "media_ingestion_jobs_title_id_fkey" FOREIGN KEY ("title_id")
    REFERENCES "catalogue_titles"("id") ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT "media_ingestion_jobs_created_by_id_fkey" FOREIGN KEY ("created_by_id")
    REFERENCES "administrators"("id") ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT "media_ingestion_jobs_ready_refs_check" CHECK (
    "state" <> 'READY'
    OR (
      "mux_asset_id" IS NOT NULL
      AND "protected_playback_ref" IS NOT NULL
    )
  )
);

CREATE UNIQUE INDEX "media_ingestion_jobs_mux_upload_id_key"
ON "media_ingestion_jobs"("mux_upload_id");
CREATE UNIQUE INDEX "media_ingestion_jobs_mux_asset_id_key"
ON "media_ingestion_jobs"("mux_asset_id");
CREATE INDEX "media_ingestion_jobs_title_id_state_updated_at_idx"
ON "media_ingestion_jobs"("title_id", "state", "updated_at" DESC);
CREATE INDEX "media_ingestion_jobs_created_by_id_created_at_idx"
ON "media_ingestion_jobs"("created_by_id", "created_at" DESC);

-- PostgreSQL partial uniqueness makes duplicate active uploads impossible even
-- if two administrator requests race each other.
CREATE UNIQUE INDEX "media_ingestion_jobs_one_active_per_title_idx"
ON "media_ingestion_jobs"("title_id")
WHERE "state" IN ('CREATED', 'UPLOADING', 'PROCESSING');

CREATE TABLE "mux_webhook_events" (
  "id" UUID NOT NULL DEFAULT gen_random_uuid(),
  "mux_event_id" VARCHAR(255) NOT NULL,
  "event_type" VARCHAR(120) NOT NULL,
  "payload_sha256" CHAR(64) NOT NULL,
  "ingestion_job_id" UUID,
  "mux_created_at" TIMESTAMPTZ(3),
  "received_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "processed_at" TIMESTAMPTZ(3),
  CONSTRAINT "mux_webhook_events_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "mux_webhook_events_ingestion_job_id_fkey" FOREIGN KEY ("ingestion_job_id")
    REFERENCES "media_ingestion_jobs"("id") ON DELETE SET NULL ON UPDATE CASCADE
);

CREATE UNIQUE INDEX "mux_webhook_events_mux_event_id_key"
ON "mux_webhook_events"("mux_event_id");
CREATE INDEX "mux_webhook_events_event_type_received_at_idx"
ON "mux_webhook_events"("event_type", "received_at" DESC);
CREATE INDEX "mux_webhook_events_ingestion_job_id_received_at_idx"
ON "mux_webhook_events"("ingestion_job_id", "received_at" DESC);
