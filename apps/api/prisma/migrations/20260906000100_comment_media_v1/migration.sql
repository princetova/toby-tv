-- Additive media metadata for one validated GIF or sticker per comment.
CREATE TYPE "SocialMediaAssetType" AS ENUM ('GIF', 'STICKER');
CREATE TYPE "SocialMediaSource" AS ENUM ('TENOR', 'TOBY_TV');

ALTER TABLE "comments"
ADD COLUMN "media_type" "SocialMediaAssetType",
ADD COLUMN "media_source" "SocialMediaSource",
ADD COLUMN "media_id" VARCHAR(128),
ADD COLUMN "media_preview_ref" VARCHAR(2048),
ADD COLUMN "media_ref" VARCHAR(2048),
ADD COLUMN "media_width" INTEGER,
ADD COLUMN "media_height" INTEGER,
ADD COLUMN "media_alt_text" VARCHAR(160);

ALTER TABLE "comments"
ADD CONSTRAINT "comments_media_complete_check" CHECK (
  (
    "media_type" IS NULL AND
    "media_source" IS NULL AND
    "media_id" IS NULL AND
    "media_preview_ref" IS NULL AND
    "media_ref" IS NULL AND
    "media_width" IS NULL AND
    "media_height" IS NULL AND
    "media_alt_text" IS NULL
  ) OR (
    "media_type" IS NOT NULL AND
    "media_source" IS NOT NULL AND
    "media_id" IS NOT NULL AND
    "media_preview_ref" IS NOT NULL AND
    "media_ref" IS NOT NULL AND
    "media_width" BETWEEN 1 AND 8192 AND
    "media_height" BETWEEN 1 AND 8192
  )
),
ADD CONSTRAINT "comments_media_source_check" CHECK (
  "media_type" IS NULL OR
  ("media_type" = 'GIF' AND "media_source" = 'TENOR') OR
  ("media_type" = 'STICKER' AND "media_source" = 'TOBY_TV')
);
