ALTER TABLE "catalogue_titles"
  ADD COLUMN "coming_soon_enabled" BOOLEAN NOT NULL DEFAULT false,
  ADD COLUMN "coming_soon_release_at" TIMESTAMPTZ(3),
  ADD COLUMN "coming_soon_message" VARCHAR(200);

CREATE INDEX "catalogue_titles_coming_soon_enabled_coming_soon_release_at_id_idx"
  ON "catalogue_titles"("coming_soon_enabled", "coming_soon_release_at", "id");

CREATE TABLE "coming_soon_reminders" (
  "profile_id" UUID NOT NULL,
  "title_id" UUID NOT NULL,
  "created_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "coming_soon_reminders_pkey" PRIMARY KEY ("profile_id", "title_id"),
  CONSTRAINT "coming_soon_reminders_profile_id_fkey"
    FOREIGN KEY ("profile_id") REFERENCES "viewing_profiles"("id") ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT "coming_soon_reminders_title_id_fkey"
    FOREIGN KEY ("title_id") REFERENCES "catalogue_titles"("id") ON DELETE CASCADE ON UPDATE CASCADE
);

CREATE INDEX "coming_soon_reminders_title_id_profile_id_idx"
  ON "coming_soon_reminders"("title_id", "profile_id");
