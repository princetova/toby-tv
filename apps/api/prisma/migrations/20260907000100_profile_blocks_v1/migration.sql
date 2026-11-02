CREATE TABLE "profile_blocks" (
  "blocker_profile_id" UUID NOT NULL,
  "blocked_profile_id" UUID NOT NULL,
  "created_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "profile_blocks_pkey" PRIMARY KEY ("blocker_profile_id", "blocked_profile_id"),
  CONSTRAINT "profile_blocks_not_self_check" CHECK ("blocker_profile_id" <> "blocked_profile_id"),
  CONSTRAINT "profile_blocks_blocker_profile_id_fkey" FOREIGN KEY ("blocker_profile_id") REFERENCES "viewing_profiles"("id") ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT "profile_blocks_blocked_profile_id_fkey" FOREIGN KEY ("blocked_profile_id") REFERENCES "viewing_profiles"("id") ON DELETE CASCADE ON UPDATE CASCADE
);

CREATE INDEX "profile_blocks_blocker_profile_id_created_at_blocked_profile_id_idx"
  ON "profile_blocks"("blocker_profile_id", "created_at" DESC, "blocked_profile_id");
CREATE INDEX "profile_blocks_blocked_profile_id_blocker_profile_id_idx"
  ON "profile_blocks"("blocked_profile_id", "blocker_profile_id");
