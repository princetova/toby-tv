-- Additive community micro-review vocabulary and profile-scoped movie selections.
CREATE TABLE "micro_review_tags" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "emoji" VARCHAR(16) NOT NULL,
    "label" VARCHAR(80) NOT NULL,
    "enabled" BOOLEAN NOT NULL DEFAULT true,
    "display_order" INTEGER NOT NULL DEFAULT 0,
    "created_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(3) NOT NULL,
    CONSTRAINT "micro_review_tags_pkey" PRIMARY KEY ("id")
);

CREATE TABLE "movie_micro_review_selections" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "profile_id" UUID NOT NULL,
    "title_id" UUID NOT NULL,
    "tag_id" UUID NOT NULL,
    "created_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "movie_micro_review_selections_pkey" PRIMARY KEY ("id")
);

CREATE UNIQUE INDEX "micro_review_tags_label_key" ON "micro_review_tags"("label");
CREATE INDEX "micro_review_tags_enabled_display_order_id_idx" ON "micro_review_tags"("enabled", "display_order", "id");
CREATE UNIQUE INDEX "movie_micro_review_selections_profile_id_title_id_tag_id_key" ON "movie_micro_review_selections"("profile_id", "title_id", "tag_id");
CREATE INDEX "movie_micro_review_selections_title_id_tag_id_profile_id_idx" ON "movie_micro_review_selections"("title_id", "tag_id", "profile_id");
CREATE INDEX "movie_micro_review_selections_profile_id_title_id_idx" ON "movie_micro_review_selections"("profile_id", "title_id");
CREATE INDEX "movie_micro_review_selections_tag_id_title_id_idx" ON "movie_micro_review_selections"("tag_id", "title_id");

ALTER TABLE "movie_micro_review_selections" ADD CONSTRAINT "movie_micro_review_selections_profile_id_fkey" FOREIGN KEY ("profile_id") REFERENCES "viewing_profiles"("id") ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "movie_micro_review_selections" ADD CONSTRAINT "movie_micro_review_selections_title_id_fkey" FOREIGN KEY ("title_id") REFERENCES "catalogue_titles"("id") ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "movie_micro_review_selections" ADD CONSTRAINT "movie_micro_review_selections_tag_id_fkey" FOREIGN KEY ("tag_id") REFERENCES "micro_review_tags"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

INSERT INTO "micro_review_tags" ("id", "emoji", "label", "enabled", "display_order", "updated_at") VALUES
('a1000000-0000-4000-8000-000000000001', '🍿', 'Absolute Cinema', true, 10, CURRENT_TIMESTAMP),
('a1000000-0000-4000-8000-000000000002', '🔥', 'Peak', true, 20, CURRENT_TIMESTAMP),
('a1000000-0000-4000-8000-000000000003', '🤯', 'Brain-Melting Twist', true, 30, CURRENT_TIMESTAMP),
('a1000000-0000-4000-8000-000000000004', '😭', 'Bring Tissues', true, 40, CURRENT_TIMESTAMP),
('a1000000-0000-4000-8000-000000000005', '😂', 'Couldn''t Stop Laughing', true, 50, CURRENT_TIMESTAMP),
('a1000000-0000-4000-8000-000000000006', '😬', 'Don''t Watch Alone', true, 60, CURRENT_TIMESTAMP),
('a1000000-0000-4000-8000-000000000007', '🛋️', 'Easy Watch', true, 70, CURRENT_TIMESTAMP),
('a1000000-0000-4000-8000-000000000008', '😴', 'Slow Burn', true, 80, CURRENT_TIMESTAMP),
('a1000000-0000-4000-8000-000000000009', '🎬', 'Great Cinematography', true, 90, CURRENT_TIMESTAMP),
('a1000000-0000-4000-8000-000000000010', '❤️', 'Date Night Worthy', true, 100, CURRENT_TIMESTAMP);
