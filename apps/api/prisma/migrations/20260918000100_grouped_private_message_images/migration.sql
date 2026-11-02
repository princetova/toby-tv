-- Allow one private message to own an ordered group of approved image uploads.
ALTER TABLE "private_message_image_uploads"
ADD COLUMN "message_order" INTEGER;

-- Existing one-photo messages remain the first (and only) gallery item.
UPDATE "private_message_image_uploads"
SET "message_order" = 0
WHERE "message_id" IS NOT NULL;

DROP INDEX "private_message_image_uploads_message_id_key";

CREATE INDEX "private_message_image_uploads_message_id_message_order_id_idx"
ON "private_message_image_uploads"("message_id", "message_order", "id");

ALTER TABLE "private_message_image_uploads"
ADD CONSTRAINT "private_message_image_uploads_message_order_check" CHECK (
  ("message_id" IS NULL AND "message_order" IS NULL) OR
  ("message_id" IS NOT NULL AND "message_order" BETWEEN 0 AND 9)
);
