-- Remove runtime database dependence on the legacy public playback ID while
-- retaining the separately provisioned protected playback reference.
ALTER TABLE "catalogue_titles"
DROP CONSTRAINT "catalogue_titles_playback_pair_check";

ALTER TABLE "catalogue_titles"
ADD CONSTRAINT "catalogue_titles_playback_reference_check"
CHECK (
  (
    "playback_provider" IS NULL
    AND "playback_ref" IS NULL
    AND "protected_playback_ref" IS NULL
  )
  OR
  (
    "playback_provider" IS NOT NULL
    AND (
      "playback_ref" IS NOT NULL
      OR "protected_playback_ref" IS NOT NULL
    )
  )
);

UPDATE "catalogue_titles"
SET
  "poster_ref" = CASE
    WHEN "poster_ref" LIKE 'https://image.mux.com/%/thumbnail.jpg%'
      THEN 'mux-thumbnail://protected'
    ELSE "poster_ref"
  END,
  "backdrop_ref" = CASE
    WHEN "backdrop_ref" LIKE 'https://image.mux.com/%/thumbnail.jpg%'
      THEN 'mux-thumbnail://protected'
    ELSE "backdrop_ref"
  END,
  "playback_ref" = NULL
WHERE "slug" = 'big-buck-bunny'
  AND "playback_provider" = 'MUX'
  AND "protected_playback_ref" IS NOT NULL;
