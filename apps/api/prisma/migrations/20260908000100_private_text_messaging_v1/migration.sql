-- CreateEnum
CREATE TYPE "PrivateMessageType" AS ENUM ('TEXT', 'IMAGE', 'GIF', 'STICKER');

-- CreateTable
CREATE TABLE "private_conversations" (
    "id" UUID NOT NULL,
    "profile_low_id" UUID NOT NULL,
    "profile_high_id" UUID NOT NULL,
    "created_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(3) NOT NULL,

    CONSTRAINT "private_conversations_pkey" PRIMARY KEY ("id"),
    CONSTRAINT "private_conversations_distinct_profiles_check" CHECK ("profile_low_id" < "profile_high_id")
);

-- CreateTable
CREATE TABLE "private_messages" (
    "id" UUID NOT NULL,
    "conversation_id" UUID NOT NULL,
    "sender_profile_id" UUID NOT NULL,
    "client_operation_id" UUID NOT NULL,
    "type" "PrivateMessageType" NOT NULL DEFAULT 'TEXT',
    "body" VARCHAR(2000) NOT NULL,
    "created_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "private_messages_pkey" PRIMARY KEY ("id"),
    CONSTRAINT "private_messages_non_empty_body_check" CHECK (length(btrim("body")) > 0)
);

-- CreateIndex
CREATE UNIQUE INDEX "private_conversations_profile_low_id_profile_high_id_key" ON "private_conversations"("profile_low_id", "profile_high_id");

-- CreateIndex
CREATE INDEX "private_conversations_profile_low_id_updated_at_id_idx" ON "private_conversations"("profile_low_id", "updated_at" DESC, "id" DESC);

-- CreateIndex
CREATE INDEX "private_conversations_profile_high_id_updated_at_id_idx" ON "private_conversations"("profile_high_id", "updated_at" DESC, "id" DESC);

-- CreateIndex
CREATE UNIQUE INDEX "private_messages_sender_profile_id_client_operation_id_key" ON "private_messages"("sender_profile_id", "client_operation_id");

-- CreateIndex
CREATE INDEX "private_messages_conversation_id_created_at_id_idx" ON "private_messages"("conversation_id", "created_at" DESC, "id" DESC);

-- CreateIndex
CREATE INDEX "private_messages_sender_profile_id_created_at_id_idx" ON "private_messages"("sender_profile_id", "created_at" DESC, "id" DESC);

-- AddForeignKey
ALTER TABLE "private_conversations" ADD CONSTRAINT "private_conversations_profile_low_id_fkey" FOREIGN KEY ("profile_low_id") REFERENCES "viewing_profiles"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "private_conversations" ADD CONSTRAINT "private_conversations_profile_high_id_fkey" FOREIGN KEY ("profile_high_id") REFERENCES "viewing_profiles"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "private_messages" ADD CONSTRAINT "private_messages_conversation_id_fkey" FOREIGN KEY ("conversation_id") REFERENCES "private_conversations"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "private_messages" ADD CONSTRAINT "private_messages_sender_profile_id_fkey" FOREIGN KEY ("sender_profile_id") REFERENCES "viewing_profiles"("id") ON DELETE CASCADE ON UPDATE CASCADE;
