CREATE TYPE "ChatRequestStatus" AS ENUM ('PENDING', 'ACCEPTED', 'DECLINED', 'CANCELLED');

CREATE TABLE "chat_requests" (
  "id" UUID NOT NULL,
  "request_id" UUID NOT NULL,
  "pair_low" UUID NOT NULL,
  "pair_high" UUID NOT NULL,
  "sender_id" UUID NOT NULL,
  "recipient_id" UUID NOT NULL,
  "status" "ChatRequestStatus" NOT NULL DEFAULT 'PENDING',
  "created_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updated_at" TIMESTAMPTZ(3) NOT NULL,
  CONSTRAINT "chat_requests_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "chat_requests_pair_check" CHECK (
    "sender_id" <> "recipient_id" AND
    "pair_low" = LEAST("sender_id", "recipient_id") AND
    "pair_high" = GREATEST("sender_id", "recipient_id")
  ),
  CONSTRAINT "chat_requests_sender_id_fkey" FOREIGN KEY ("sender_id") REFERENCES "viewing_profiles"("id") ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT "chat_requests_recipient_id_fkey" FOREIGN KEY ("recipient_id") REFERENCES "viewing_profiles"("id") ON DELETE CASCADE ON UPDATE CASCADE
);
CREATE UNIQUE INDEX "chat_requests_request_id_key" ON "chat_requests"("request_id");
CREATE UNIQUE INDEX "chat_requests_pair_low_pair_high_key" ON "chat_requests"("pair_low", "pair_high");
CREATE INDEX "chat_requests_recipient_id_status_created_at_request_id_idx" ON "chat_requests"("recipient_id", "status", "created_at" DESC, "request_id" DESC);
CREATE INDEX "chat_requests_sender_id_status_created_at_idx" ON "chat_requests"("sender_id", "status", "created_at" DESC);
