-- Delivery is acknowledged by the recipient after realtime or HTTP sync.
-- Existing history remains conservatively unacknowledged.
ALTER TABLE "private_conversation_participants"
    ADD COLUMN "last_delivered_message_id" UUID,
    ADD COLUMN "last_delivered_at" TIMESTAMPTZ(3);

-- Supports monotonic unread recomputation for one sender within a conversation.
CREATE INDEX "private_messages_conversation_id_sender_profile_id_created_at_id_idx"
    ON "private_messages"("conversation_id", "sender_profile_id", "created_at" DESC, "id" DESC);
