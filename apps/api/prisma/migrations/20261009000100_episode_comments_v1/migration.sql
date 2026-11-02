-- Preserve existing movie comments while making the target explicit.
-- A comment belongs to exactly one viewer-facing target: a movie title or episode.
ALTER TABLE "comments"
ALTER COLUMN "title_id" DROP NOT NULL,
ADD COLUMN "episode_id" UUID;

ALTER TABLE "comments"
ADD CONSTRAINT "comments_episode_id_fkey"
FOREIGN KEY ("episode_id") REFERENCES "catalogue_episodes"("id")
ON DELETE CASCADE ON UPDATE CASCADE;

ALTER TABLE "comments"
ADD CONSTRAINT "comments_exactly_one_target_check"
CHECK (
  ("title_id" IS NOT NULL AND "episode_id" IS NULL)
  OR
  ("title_id" IS NULL AND "episode_id" IS NOT NULL)
);

CREATE INDEX "comments_episode_id_parent_comment_id_moderation_state_created_at_id_idx"
ON "comments" ("episode_id", "parent_comment_id", "moderation_state", "created_at" DESC, "id");

ALTER TABLE "notifications"
ADD COLUMN "episode_id" UUID;

ALTER TABLE "notifications"
ADD CONSTRAINT "notifications_episode_id_fkey"
FOREIGN KEY ("episode_id") REFERENCES "catalogue_episodes"("id")
ON DELETE SET NULL ON UPDATE CASCADE;

CREATE INDEX "notifications_episode_id_type_idx"
ON "notifications" ("episode_id", "type");
