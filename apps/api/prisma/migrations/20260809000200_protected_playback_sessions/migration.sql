-- Add protected playback references without removing the existing public demo
-- playback ID. The public ID remains a temporary v0.7 migration limitation.
ALTER TABLE "catalogue_titles"
ADD COLUMN "protected_playback_ref" VARCHAR(255);

ALTER TABLE "catalogue_episodes"
ADD COLUMN "playback_provider" "PlaybackProvider",
ADD COLUMN "protected_playback_ref" VARCHAR(255);

ALTER TABLE "catalogue_titles"
ADD CONSTRAINT "catalogue_titles_protected_playback_provider_check"
CHECK (
  "protected_playback_ref" IS NULL
  OR "playback_provider" IS NOT NULL
);

ALTER TABLE "catalogue_episodes"
ADD CONSTRAINT "catalogue_episodes_protected_playback_provider_check"
CHECK (
  ("playback_provider" IS NULL AND "protected_playback_ref" IS NULL)
  OR
  ("playback_provider" IS NOT NULL AND "protected_playback_ref" IS NOT NULL)
);

UPDATE "catalogue_titles"
SET "protected_playback_ref" = 'lKz89oVkj9sxnffNi54uobPOJAC4NMju6Z85W01Yxl018'
WHERE "slug" = 'big-buck-bunny'
  AND "playback_provider" = 'MUX'
  AND "playback_ref" = 'O5EdQFELKI1GDL5p3GUPzcB8A9cR003GZVf6Eegoh3R8'
  AND "protected_playback_ref" IS NULL;
