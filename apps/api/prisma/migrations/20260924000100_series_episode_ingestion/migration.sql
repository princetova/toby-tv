-- Extend existing secure ingestion so a job may target a series episode while
-- preserving every existing movie ingestion row and title ownership link.
ALTER TABLE "media_ingestion_jobs"
ADD COLUMN "episode_id" UUID;

ALTER TABLE "media_ingestion_jobs"
ADD CONSTRAINT "media_ingestion_jobs_episode_id_fkey"
FOREIGN KEY ("episode_id") REFERENCES "catalogue_episodes"("id")
ON DELETE RESTRICT ON UPDATE CASCADE;

CREATE INDEX "media_ingestion_jobs_episode_id_state_updated_at_idx"
ON "media_ingestion_jobs"("episode_id", "state", "updated_at" DESC);

-- The existing title-level partial unique index remains authoritative and
-- race-safe. This target index additionally documents and accelerates the
-- episode-specific active-job lookup without rewriting old constraints.
CREATE UNIQUE INDEX "media_ingestion_jobs_one_active_per_episode_idx"
ON "media_ingestion_jobs"("episode_id")
WHERE "episode_id" IS NOT NULL
  AND "state" IN ('CREATED', 'UPLOADING', 'PROCESSING');
