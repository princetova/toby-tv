-- Additive profile-scoped recent Blind Box pick history.
CREATE TABLE "blind_box_picks" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "profile_id" UUID NOT NULL,
    "title_id" UUID NOT NULL,
    "mood" VARCHAR(32) NOT NULL,
    "created_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "blind_box_picks_pkey" PRIMARY KEY ("id")
);

CREATE INDEX "blind_box_picks_profile_id_created_at_id_idx" ON "blind_box_picks"("profile_id", "created_at" DESC, "id");
CREATE INDEX "blind_box_picks_profile_id_title_id_created_at_idx" ON "blind_box_picks"("profile_id", "title_id", "created_at" DESC);

ALTER TABLE "blind_box_picks" ADD CONSTRAINT "blind_box_picks_profile_id_fkey" FOREIGN KEY ("profile_id") REFERENCES "viewing_profiles"("id") ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "blind_box_picks" ADD CONSTRAINT "blind_box_picks_title_id_fkey" FOREIGN KEY ("title_id") REFERENCES "catalogue_titles"("id") ON DELETE CASCADE ON UPDATE CASCADE;
