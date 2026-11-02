-- Additive Mood & Vibe Discovery vocabulary and title assignments.
CREATE TABLE "mood_vibes" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "emoji" VARCHAR(16) NOT NULL,
    "label" VARCHAR(80) NOT NULL,
    "description" VARCHAR(200),
    "enabled" BOOLEAN NOT NULL DEFAULT true,
    "display_order" INTEGER NOT NULL DEFAULT 0,
    "created_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(3) NOT NULL,
    CONSTRAINT "mood_vibes_pkey" PRIMARY KEY ("id")
);

CREATE TABLE "title_mood_vibes" (
    "title_id" UUID NOT NULL,
    "vibe_id" UUID NOT NULL,
    "created_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "title_mood_vibes_pkey" PRIMARY KEY ("title_id", "vibe_id")
);

CREATE UNIQUE INDEX "mood_vibes_label_key" ON "mood_vibes"("label");
CREATE INDEX "mood_vibes_enabled_display_order_id_idx" ON "mood_vibes"("enabled", "display_order", "id");
CREATE INDEX "title_mood_vibes_vibe_id_title_id_idx" ON "title_mood_vibes"("vibe_id", "title_id");

ALTER TABLE "title_mood_vibes" ADD CONSTRAINT "title_mood_vibes_title_id_fkey" FOREIGN KEY ("title_id") REFERENCES "catalogue_titles"("id") ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "title_mood_vibes" ADD CONSTRAINT "title_mood_vibes_vibe_id_fkey" FOREIGN KEY ("vibe_id") REFERENCES "mood_vibes"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

INSERT INTO "mood_vibes" ("id", "emoji", "label", "description", "enabled", "display_order", "updated_at") VALUES
('b1000000-0000-4000-8000-000000000001', '🌧️', 'Rainy Night', 'Moody stories for settling in while the weather closes around you.', true, 10, CURRENT_TIMESTAMP),
('b1000000-0000-4000-8000-000000000002', '🧠', 'Mind-Bending', 'Twists, puzzles, and ideas that reward close attention.', true, 20, CURRENT_TIMESTAMP),
('b1000000-0000-4000-8000-000000000003', '❤️', 'Date Night', 'A shared watch with romance, chemistry, or crowd-pleasing charm.', true, 30, CURRENT_TIMESTAMP),
('b1000000-0000-4000-8000-000000000004', '😌', 'Comfort Watch', 'Warm, familiar, and easy to return to.', true, 40, CURRENT_TIMESTAMP),
('b1000000-0000-4000-8000-000000000005', '🔥', 'Adrenaline', 'Fast, tense, and driven by momentum.', true, 50, CURRENT_TIMESTAMP),
('b1000000-0000-4000-8000-000000000006', '🌙', 'Late Night', 'Atmospheric viewing that fits the quiet after dark.', true, 60, CURRENT_TIMESTAMP),
('b1000000-0000-4000-8000-000000000007', '😂', 'I Need a Laugh', 'Comedy-first picks for an immediate lift.', true, 70, CURRENT_TIMESTAMP),
('b1000000-0000-4000-8000-000000000008', '😱', 'Keep Me Awake', 'Suspenseful, frightening, or impossible to ignore.', true, 80, CURRENT_TIMESTAMP),
('b1000000-0000-4000-8000-000000000009', '🥹', 'Emotional', 'Stories built to land with real feeling.', true, 90, CURRENT_TIMESTAMP),
('b1000000-0000-4000-8000-000000000010', '🌀', 'Weird & Unpredictable', 'Offbeat choices that resist the obvious path.', true, 100, CURRENT_TIMESTAMP),
('b1000000-0000-4000-8000-000000000011', '🛋️', 'Easy Watch', 'Low-friction viewing for a relaxed session.', true, 110, CURRENT_TIMESTAMP),
('b1000000-0000-4000-8000-000000000012', '🎬', 'Serious Cinema', 'Deliberate filmmaking with weight, craft, and ambition.', true, 120, CURRENT_TIMESTAMP)
ON CONFLICT ("id") DO NOTHING;
