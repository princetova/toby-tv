-- Preserve the existing ON DELETE SET NULL relationship. A detached upload
-- may retain its bounded gallery order; no viewer data is removed.
ALTER TABLE "private_message_image_uploads"
DROP CONSTRAINT "private_message_image_uploads_message_order_check";

ALTER TABLE "private_message_image_uploads"
ADD CONSTRAINT "private_message_image_uploads_message_order_check" CHECK (
  ("message_order" IS NULL OR "message_order" BETWEEN 0 AND 9) AND
  ("message_id" IS NULL OR "message_order" IS NOT NULL)
);
