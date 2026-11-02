-- CreateEnum
CREATE TYPE "PushPlatform" AS ENUM ('ANDROID', 'IOS', 'WEB');

-- AlterTable
ALTER TABLE "notifications"
ADD COLUMN "push_attempts" INTEGER NOT NULL DEFAULT 0,
ADD COLUMN "push_next_attempt_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
ADD COLUMN "push_lease_until" TIMESTAMPTZ(3),
ADD COLUMN "push_delivered_at" TIMESTAMPTZ(3),
ADD COLUMN "push_skipped_at" TIMESTAMPTZ(3),
ADD COLUMN "push_last_error_code" VARCHAR(80);

-- CreateTable
CREATE TABLE "push_notification_devices" (
    "id" UUID NOT NULL,
    "user_id" UUID NOT NULL,
    "token" VARCHAR(512) NOT NULL,
    "platform" "PushPlatform" NOT NULL,
    "created_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(3) NOT NULL,
    "last_seen_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "push_notification_devices_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE UNIQUE INDEX "push_notification_devices_token_key"
ON "push_notification_devices"("token");

-- CreateIndex
CREATE INDEX "push_notification_devices_user_id_updated_at_idx"
ON "push_notification_devices"("user_id", "updated_at" DESC);

-- CreateIndex
CREATE INDEX "notifications_push_delivered_at_push_skipped_at_push_next_attempt_at_push_lease_until_idx"
ON "notifications"("push_delivered_at", "push_skipped_at", "push_next_attempt_at", "push_lease_until");

-- AddForeignKey
ALTER TABLE "push_notification_devices"
ADD CONSTRAINT "push_notification_devices_user_id_fkey"
FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;
