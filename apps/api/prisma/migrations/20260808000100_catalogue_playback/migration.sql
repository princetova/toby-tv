-- Add public playback references and content-rights metadata without changing
-- or removing any existing catalogue records.
CREATE TYPE "PlaybackProvider" AS ENUM ('MUX');

ALTER TABLE "catalogue_titles"
ADD COLUMN "playback_provider" "PlaybackProvider",
ADD COLUMN "playback_ref" VARCHAR(255),
ADD COLUMN "licence_name" VARCHAR(160),
ADD COLUMN "attribution_text" TEXT,
ADD COLUMN "rights_source_url" VARCHAR(500);

ALTER TABLE "catalogue_titles"
ADD CONSTRAINT "catalogue_titles_playback_pair_check"
CHECK (
  ("playback_provider" IS NULL AND "playback_ref" IS NULL)
  OR
  ("playback_provider" IS NOT NULL AND "playback_ref" IS NOT NULL)
);
