-- Add contextual private-message metadata without changing existing rows.
ALTER TABLE "private_messages"
    ADD COLUMN "reply_to_message_id" UUID,
    ADD COLUMN "forwarded_from_message_id" UUID,
    ADD COLUMN "edited_at" TIMESTAMPTZ(3),
    ADD COLUMN "deleted_for_everyone_at" TIMESTAMPTZ(3),
    ADD CONSTRAINT "private_messages_edit_time_check"
      CHECK ("edited_at" IS NULL OR "edited_at" >= "created_at"),
    ADD CONSTRAINT "private_messages_delete_time_check"
      CHECK ("deleted_for_everyone_at" IS NULL OR "deleted_for_everyone_at" >= "created_at");

CREATE INDEX "private_messages_reply_to_message_id_idx"
ON "private_messages"("reply_to_message_id");
CREATE INDEX "private_messages_forwarded_from_message_id_idx"
ON "private_messages"("forwarded_from_message_id");

ALTER TABLE "private_messages"
ADD CONSTRAINT "private_messages_reply_to_message_id_fkey"
FOREIGN KEY ("reply_to_message_id") REFERENCES "private_messages"("id")
ON DELETE SET NULL ON UPDATE CASCADE;
ALTER TABLE "private_messages"
ADD CONSTRAINT "private_messages_forwarded_from_message_id_fkey"
FOREIGN KEY ("forwarded_from_message_id") REFERENCES "private_messages"("id")
ON DELETE SET NULL ON UPDATE CASCADE;

CREATE TABLE "private_message_reactions" (
    "message_id" UUID NOT NULL,
    "profile_id" UUID NOT NULL,
    "reaction" VARCHAR(16) NOT NULL,
    "created_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(3) NOT NULL,
    CONSTRAINT "private_message_reactions_pkey" PRIMARY KEY ("message_id", "profile_id"),
    CONSTRAINT "private_message_reactions_allowed_check"
      CHECK ("reaction" IN ('👍', '❤️', '😂', '😮', '😢', '🙏'))
);

CREATE INDEX "private_message_reactions_message_id_reaction_idx"
ON "private_message_reactions"("message_id", "reaction");
CREATE INDEX "private_message_reactions_profile_id_updated_at_idx"
ON "private_message_reactions"("profile_id", "updated_at" DESC);

ALTER TABLE "private_message_reactions"
ADD CONSTRAINT "private_message_reactions_message_id_fkey"
FOREIGN KEY ("message_id") REFERENCES "private_messages"("id")
ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "private_message_reactions"
ADD CONSTRAINT "private_message_reactions_profile_id_fkey"
FOREIGN KEY ("profile_id") REFERENCES "viewing_profiles"("id")
ON DELETE CASCADE ON UPDATE CASCADE;

CREATE TABLE "private_message_preferences" (
    "message_id" UUID NOT NULL,
    "profile_id" UUID NOT NULL,
    "starred_at" TIMESTAMPTZ(3),
    "pinned_at" TIMESTAMPTZ(3),
    "hidden_at" TIMESTAMPTZ(3),
    "created_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(3) NOT NULL,
    CONSTRAINT "private_message_preferences_pkey" PRIMARY KEY ("message_id", "profile_id")
);

CREATE INDEX "private_message_preferences_profile_id_starred_at_message_id_idx"
ON "private_message_preferences"("profile_id", "starred_at" DESC, "message_id");
CREATE INDEX "private_message_preferences_profile_id_pinned_at_message_id_idx"
ON "private_message_preferences"("profile_id", "pinned_at" DESC, "message_id");
CREATE INDEX "private_message_preferences_profile_id_hidden_at_message_id_idx"
ON "private_message_preferences"("profile_id", "hidden_at", "message_id");

ALTER TABLE "private_message_preferences"
ADD CONSTRAINT "private_message_preferences_message_id_fkey"
FOREIGN KEY ("message_id") REFERENCES "private_messages"("id")
ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "private_message_preferences"
ADD CONSTRAINT "private_message_preferences_profile_id_fkey"
FOREIGN KEY ("profile_id") REFERENCES "viewing_profiles"("id")
ON DELETE CASCADE ON UPDATE CASCADE;
