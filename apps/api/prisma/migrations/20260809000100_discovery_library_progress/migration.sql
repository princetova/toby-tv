-- Add profile-scoped library and viewing progress without modifying existing
-- account, profile, catalogue, or playback rows.
CREATE TABLE "my_list_entries" (
  "id" UUID NOT NULL DEFAULT gen_random_uuid(),
  "profile_id" UUID NOT NULL,
  "title_id" UUID NOT NULL,
  "created_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "my_list_entries_pkey" PRIMARY KEY ("id")
);

CREATE TABLE "watch_progress" (
  "id" UUID NOT NULL DEFAULT gen_random_uuid(),
  "profile_id" UUID NOT NULL,
  "title_id" UUID NOT NULL,
  "episode_id" UUID,
  "content_key" VARCHAR(48) NOT NULL,
  "position_seconds" INTEGER NOT NULL,
  "duration_seconds" INTEGER NOT NULL,
  "completed" BOOLEAN NOT NULL DEFAULT false,
  "last_watched_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "created_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updated_at" TIMESTAMPTZ(3) NOT NULL,
  CONSTRAINT "watch_progress_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "watch_progress_position_check" CHECK (
    "position_seconds" >= 0 AND
    "duration_seconds" > 0 AND
    "position_seconds" <= "duration_seconds"
  ),
  CONSTRAINT "watch_progress_content_key_check" CHECK (
    "content_key" = CASE
      WHEN "episode_id" IS NULL THEN 'title:' || "title_id"::text
      ELSE 'episode:' || "episode_id"::text
    END
  )
);

CREATE UNIQUE INDEX "my_list_entries_profile_id_title_id_key"
ON "my_list_entries"("profile_id", "title_id");
CREATE INDEX "my_list_entries_profile_id_created_at_id_idx"
ON "my_list_entries"("profile_id", "created_at" DESC, "id");

CREATE UNIQUE INDEX "watch_progress_profile_id_content_key_key"
ON "watch_progress"("profile_id", "content_key");
CREATE INDEX "watch_progress_profile_id_completed_last_watched_at_id_idx"
ON "watch_progress"("profile_id", "completed", "last_watched_at" DESC, "id");
CREATE INDEX "watch_progress_title_id_idx" ON "watch_progress"("title_id");
CREATE INDEX "watch_progress_episode_id_idx" ON "watch_progress"("episode_id");

ALTER TABLE "my_list_entries"
ADD CONSTRAINT "my_list_entries_profile_id_fkey"
FOREIGN KEY ("profile_id") REFERENCES "viewing_profiles"("id")
ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "my_list_entries"
ADD CONSTRAINT "my_list_entries_title_id_fkey"
FOREIGN KEY ("title_id") REFERENCES "catalogue_titles"("id")
ON DELETE CASCADE ON UPDATE CASCADE;

ALTER TABLE "watch_progress"
ADD CONSTRAINT "watch_progress_profile_id_fkey"
FOREIGN KEY ("profile_id") REFERENCES "viewing_profiles"("id")
ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "watch_progress"
ADD CONSTRAINT "watch_progress_title_id_fkey"
FOREIGN KEY ("title_id") REFERENCES "catalogue_titles"("id")
ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "watch_progress"
ADD CONSTRAINT "watch_progress_episode_id_fkey"
FOREIGN KEY ("episode_id") REFERENCES "catalogue_episodes"("id")
ON DELETE CASCADE ON UPDATE CASCADE;
