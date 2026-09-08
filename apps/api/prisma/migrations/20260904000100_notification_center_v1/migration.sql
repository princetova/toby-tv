CREATE TYPE "NotificationType" AS ENUM (
  'CHAT_REQUEST_RECEIVED',
  'CHAT_REQUEST_ACCEPTED',
  'COMMENT_REPLY',
  'COMMENT_LIKE',
  'SYSTEM_ANNOUNCEMENT'
);

CREATE TABLE "notifications" (
  "id" UUID NOT NULL,
  "recipient_profile_id" UUID NOT NULL,
  "actor_profile_id" UUID,
  "type" "NotificationType" NOT NULL,
  "title" VARCHAR(120) NOT NULL,
  "body" VARCHAR(300) NOT NULL,
  "title_id" UUID,
  "comment_id" UUID,
  "chat_request_id" UUID,
  "deduplication_key" VARCHAR(200) NOT NULL,
  "read_at" TIMESTAMPTZ(3),
  "created_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

  CONSTRAINT "notifications_pkey" PRIMARY KEY ("id")
);

CREATE UNIQUE INDEX "notifications_deduplication_key_key"
  ON "notifications"("deduplication_key");
CREATE INDEX "notifications_recipient_profile_id_created_at_id_idx"
  ON "notifications"("recipient_profile_id", "created_at" DESC, "id" DESC);
CREATE INDEX "notifications_recipient_profile_id_read_at_created_at_idx"
  ON "notifications"("recipient_profile_id", "read_at", "created_at" DESC);
CREATE INDEX "notifications_actor_profile_id_created_at_idx"
  ON "notifications"("actor_profile_id", "created_at" DESC);
CREATE INDEX "notifications_comment_id_type_idx"
  ON "notifications"("comment_id", "type");
CREATE INDEX "notifications_chat_request_id_type_idx"
  ON "notifications"("chat_request_id", "type");

ALTER TABLE "notifications"
  ADD CONSTRAINT "notifications_recipient_profile_id_fkey"
  FOREIGN KEY ("recipient_profile_id") REFERENCES "viewing_profiles"("id")
  ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "notifications"
  ADD CONSTRAINT "notifications_actor_profile_id_fkey"
  FOREIGN KEY ("actor_profile_id") REFERENCES "viewing_profiles"("id")
  ON DELETE SET NULL ON UPDATE CASCADE;
ALTER TABLE "notifications"
  ADD CONSTRAINT "notifications_title_id_fkey"
  FOREIGN KEY ("title_id") REFERENCES "catalogue_titles"("id")
  ON DELETE SET NULL ON UPDATE CASCADE;
ALTER TABLE "notifications"
  ADD CONSTRAINT "notifications_comment_id_fkey"
  FOREIGN KEY ("comment_id") REFERENCES "comments"("id")
  ON DELETE SET NULL ON UPDATE CASCADE;
ALTER TABLE "notifications"
  ADD CONSTRAINT "notifications_chat_request_id_fkey"
  FOREIGN KEY ("chat_request_id") REFERENCES "chat_requests"("id")
  ON DELETE SET NULL ON UPDATE CASCADE;
