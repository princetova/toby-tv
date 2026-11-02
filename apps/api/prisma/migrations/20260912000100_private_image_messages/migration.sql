-- Add owner-scoped, short-lived private-message image upload sessions.
CREATE TABLE "private_message_image_uploads" (
    "id" UUID NOT NULL,
    "sender_profile_id" UUID NOT NULL,
    "recipient_profile_id" UUID NOT NULL,
    "temporary_storage_key" VARCHAR(200) NOT NULL,
    "approved_storage_key" VARCHAR(200),
    "approved_ref" VARCHAR(2048),
    "mime_type" VARCHAR(32) NOT NULL,
    "file_size_bytes" INTEGER NOT NULL,
    "width" INTEGER,
    "height" INTEGER,
    "created_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "expires_at" TIMESTAMPTZ(3) NOT NULL,
    "approved_at" TIMESTAMPTZ(3),
    "cancelled_at" TIMESTAMPTZ(3),
    "used_at" TIMESTAMPTZ(3),
    "message_id" UUID,

    CONSTRAINT "private_message_image_uploads_pkey" PRIMARY KEY ("id"),
    CONSTRAINT "private_message_image_uploads_size_check" CHECK ("file_size_bytes" BETWEEN 1 AND 4194304),
    CONSTRAINT "private_message_image_uploads_dimensions_check" CHECK (
      ("width" IS NULL AND "height" IS NULL) OR
      ("width" BETWEEN 1 AND 2048 AND "height" BETWEEN 1 AND 2048)
    ),
    CONSTRAINT "private_message_image_uploads_approval_check" CHECK (
      ("approved_at" IS NULL AND "approved_storage_key" IS NULL AND "approved_ref" IS NULL AND "width" IS NULL AND "height" IS NULL) OR
      ("approved_at" IS NOT NULL AND "approved_storage_key" IS NOT NULL AND "approved_ref" IS NOT NULL AND "width" IS NOT NULL AND "height" IS NOT NULL)
    ),
    CONSTRAINT "private_message_image_uploads_use_check" CHECK (
      "used_at" IS NULL OR ("approved_at" IS NOT NULL AND "message_id" IS NOT NULL)
    )
);

CREATE UNIQUE INDEX "private_message_image_uploads_temporary_storage_key_key"
ON "private_message_image_uploads"("temporary_storage_key");
CREATE UNIQUE INDEX "private_message_image_uploads_approved_storage_key_key"
ON "private_message_image_uploads"("approved_storage_key");
CREATE UNIQUE INDEX "private_message_image_uploads_message_id_key"
ON "private_message_image_uploads"("message_id");
CREATE INDEX "private_message_image_uploads_sender_profile_id_expires_at_idx"
ON "private_message_image_uploads"("sender_profile_id", "expires_at");
CREATE INDEX "private_message_image_uploads_recipient_profile_id_expires_at_idx"
ON "private_message_image_uploads"("recipient_profile_id", "expires_at");
CREATE INDEX "private_message_image_uploads_sender_recipient_approved_idx"
ON "private_message_image_uploads"("sender_profile_id", "recipient_profile_id", "approved_at");

ALTER TABLE "private_message_image_uploads"
ADD CONSTRAINT "private_message_image_uploads_sender_profile_id_fkey"
FOREIGN KEY ("sender_profile_id") REFERENCES "viewing_profiles"("id") ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "private_message_image_uploads"
ADD CONSTRAINT "private_message_image_uploads_recipient_profile_id_fkey"
FOREIGN KEY ("recipient_profile_id") REFERENCES "viewing_profiles"("id") ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "private_message_image_uploads"
ADD CONSTRAINT "private_message_image_uploads_message_id_fkey"
FOREIGN KEY ("message_id") REFERENCES "private_messages"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- Extend the existing canonical-content constraint without changing existing rows.
ALTER TABLE "private_messages"
    DROP CONSTRAINT "private_messages_content_check",
    ADD CONSTRAINT "private_messages_content_check" CHECK (
      (
        "type" = 'TEXT' AND
        length(btrim("body")) > 0 AND
        "media_source" IS NULL AND "media_id" IS NULL AND
        "media_preview_ref" IS NULL AND "media_ref" IS NULL AND
        "media_width" IS NULL AND "media_height" IS NULL AND
        "media_alt_text" IS NULL
      ) OR (
        "type" = 'GIF' AND "body" = '' AND "media_source" = 'TENOR' AND
        "media_id" IS NOT NULL AND "media_preview_ref" IS NOT NULL AND
        "media_ref" IS NOT NULL AND "media_width" BETWEEN 1 AND 8192 AND
        "media_height" BETWEEN 1 AND 8192
      ) OR (
        "type" = 'STICKER' AND "body" = '' AND "media_source" = 'TOBY_TV' AND
        "media_id" IS NOT NULL AND "media_preview_ref" IS NOT NULL AND
        "media_ref" IS NOT NULL AND "media_width" BETWEEN 1 AND 8192 AND
        "media_height" BETWEEN 1 AND 8192
      ) OR (
        "type" = 'IMAGE' AND "body" = '' AND "media_source" IS NULL AND
        "media_id" IS NOT NULL AND "media_preview_ref" IS NOT NULL AND
        "media_ref" IS NOT NULL AND "media_width" BETWEEN 1 AND 2048 AND
        "media_height" BETWEEN 1 AND 2048
      )
    );
