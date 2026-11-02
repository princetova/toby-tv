-- Extend the persistent Notification Center with private-message events.
ALTER TYPE "NotificationType" ADD VALUE IF NOT EXISTS 'MESSAGE_RECEIVED';

-- Store per-profile read cursors and the derived bounded unread count.
CREATE TABLE "private_conversation_participants" (
    "conversation_id" UUID NOT NULL,
    "profile_id" UUID NOT NULL,
    "unread_count" INTEGER NOT NULL DEFAULT 0,
    "last_read_message_id" UUID,
    "last_read_at" TIMESTAMPTZ(3),
    "created_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(3) NOT NULL,

    CONSTRAINT "private_conversation_participants_pkey" PRIMARY KEY ("conversation_id", "profile_id"),
    CONSTRAINT "private_conversation_participants_unread_count_check" CHECK ("unread_count" >= 0)
);

-- Existing #5A history remains valid and starts acknowledged rather than
-- suddenly appearing unread after this additive migration is deployed.
INSERT INTO "private_conversation_participants" (
    "conversation_id", "profile_id", "unread_count", "created_at", "updated_at"
)
SELECT "id", "profile_low_id", 0, "created_at", "updated_at"
FROM "private_conversations"
ON CONFLICT DO NOTHING;

INSERT INTO "private_conversation_participants" (
    "conversation_id", "profile_id", "unread_count", "created_at", "updated_at"
)
SELECT "id", "profile_high_id", 0, "created_at", "updated_at"
FROM "private_conversations"
ON CONFLICT DO NOTHING;

CREATE INDEX "private_conversation_participants_profile_id_unread_count_idx"
    ON "private_conversation_participants"("profile_id", "unread_count");
CREATE INDEX "private_conversation_participants_profile_id_updated_at_conversation_id_idx"
    ON "private_conversation_participants"("profile_id", "updated_at" DESC, "conversation_id");

ALTER TABLE "private_conversation_participants"
    ADD CONSTRAINT "private_conversation_participants_conversation_id_fkey"
    FOREIGN KEY ("conversation_id") REFERENCES "private_conversations"("id")
    ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "private_conversation_participants"
    ADD CONSTRAINT "private_conversation_participants_profile_id_fkey"
    FOREIGN KEY ("profile_id") REFERENCES "viewing_profiles"("id")
    ON DELETE CASCADE ON UPDATE CASCADE;
