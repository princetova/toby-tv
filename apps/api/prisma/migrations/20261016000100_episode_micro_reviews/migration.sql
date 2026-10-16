-- Keep existing movie micro-review selections unchanged while giving each
-- episode an independently scoped set of viewer tag selections.
CREATE TABLE "episode_micro_review_selections" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "profile_id" UUID NOT NULL,
    "episode_id" UUID NOT NULL,
    "tag_id" UUID NOT NULL,
    "created_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "episode_micro_review_selections_pkey" PRIMARY KEY ("id")
);

CREATE UNIQUE INDEX "episode_micro_review_selections_profile_id_episode_id_tag_id_key"
  ON "episode_micro_review_selections"("profile_id", "episode_id", "tag_id");
CREATE INDEX "episode_micro_review_selections_episode_id_tag_id_profile_id_idx"
  ON "episode_micro_review_selections"("episode_id", "tag_id", "profile_id");
CREATE INDEX "episode_micro_review_selections_profile_id_episode_id_idx"
  ON "episode_micro_review_selections"("profile_id", "episode_id");
CREATE INDEX "episode_micro_review_selections_tag_id_episode_id_idx"
  ON "episode_micro_review_selections"("tag_id", "episode_id");

ALTER TABLE "episode_micro_review_selections"
  ADD CONSTRAINT "episode_micro_review_selections_profile_id_fkey"
  FOREIGN KEY ("profile_id") REFERENCES "viewing_profiles"("id")
  ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "episode_micro_review_selections"
  ADD CONSTRAINT "episode_micro_review_selections_episode_id_fkey"
  FOREIGN KEY ("episode_id") REFERENCES "catalogue_episodes"("id")
  ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "episode_micro_review_selections"
  ADD CONSTRAINT "episode_micro_review_selections_tag_id_fkey"
  FOREIGN KEY ("tag_id") REFERENCES "micro_review_tags"("id")
  ON DELETE RESTRICT ON UPDATE CASCADE;
