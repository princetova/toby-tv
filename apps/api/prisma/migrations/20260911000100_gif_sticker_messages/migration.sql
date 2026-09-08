-- Add canonical, server-resolved media metadata to private messages.
-- Existing TEXT rows remain unchanged and valid.
ALTER TABLE "private_messages"
    ADD COLUMN "media_source" "SocialMediaSource",
    ADD COLUMN "media_id" VARCHAR(128),
    ADD COLUMN "media_preview_ref" VARCHAR(2048),
    ADD COLUMN "media_ref" VARCHAR(2048),
    ADD COLUMN "media_width" INTEGER,
    ADD COLUMN "media_height" INTEGER,
    ADD COLUMN "media_alt_text" VARCHAR(160);

-- Replace the text-only constraint with an equivalent content integrity rule.
ALTER TABLE "private_messages"
    DROP CONSTRAINT "private_messages_non_empty_body_check",
    ADD CONSTRAINT "private_messages_content_check" CHECK (
      (
        "type" = 'TEXT' AND
        length(btrim("body")) > 0 AND
        "media_source" IS NULL AND
        "media_id" IS NULL AND
        "media_preview_ref" IS NULL AND
        "media_ref" IS NULL AND
        "media_width" IS NULL AND
        "media_height" IS NULL AND
        "media_alt_text" IS NULL
      ) OR (
        "type" = 'GIF' AND
        "body" = '' AND
        "media_source" = 'TENOR' AND
        "media_id" IS NOT NULL AND
        "media_preview_ref" IS NOT NULL AND
        "media_ref" IS NOT NULL AND
        "media_width" BETWEEN 1 AND 8192 AND
        "media_height" BETWEEN 1 AND 8192
      ) OR (
        "type" = 'STICKER' AND
        "body" = '' AND
        "media_source" = 'TOBY_TV' AND
        "media_id" IS NOT NULL AND
        "media_preview_ref" IS NOT NULL AND
        "media_ref" IS NOT NULL AND
        "media_width" BETWEEN 1 AND 8192 AND
        "media_height" BETWEEN 1 AND 8192
      )
    );
