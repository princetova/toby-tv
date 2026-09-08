CREATE TABLE "social_sticker_packs" (
  "id" UUID NOT NULL,
  "public_id" UUID NOT NULL,
  "name" VARCHAR(80) NOT NULL,
  "cover_media_ref" VARCHAR(2048),
  "enabled" BOOLEAN NOT NULL DEFAULT true,
  "sort_order" INTEGER NOT NULL DEFAULT 0,
  "created_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updated_at" TIMESTAMPTZ(3) NOT NULL,

  CONSTRAINT "social_sticker_packs_pkey" PRIMARY KEY ("id")
);

CREATE TABLE "social_stickers" (
  "id" UUID NOT NULL,
  "public_id" UUID NOT NULL,
  "pack_id" UUID NOT NULL,
  "media_ref" VARCHAR(2048) NOT NULL,
  "preview_ref" VARCHAR(2048),
  "width" INTEGER NOT NULL,
  "height" INTEGER NOT NULL,
  "alt_text" VARCHAR(160),
  "enabled" BOOLEAN NOT NULL DEFAULT true,
  "sort_order" INTEGER NOT NULL DEFAULT 0,
  "created_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updated_at" TIMESTAMPTZ(3) NOT NULL,

  CONSTRAINT "social_stickers_pkey" PRIMARY KEY ("id")
);

CREATE UNIQUE INDEX "social_sticker_packs_public_id_key"
  ON "social_sticker_packs"("public_id");
CREATE INDEX "social_sticker_packs_enabled_sort_order_public_id_idx"
  ON "social_sticker_packs"("enabled", "sort_order", "public_id");
CREATE UNIQUE INDEX "social_stickers_public_id_key"
  ON "social_stickers"("public_id");
CREATE INDEX "social_stickers_pack_id_enabled_sort_order_public_id_idx"
  ON "social_stickers"("pack_id", "enabled", "sort_order", "public_id");

ALTER TABLE "social_stickers"
  ADD CONSTRAINT "social_stickers_pack_id_fkey"
  FOREIGN KEY ("pack_id") REFERENCES "social_sticker_packs"("id")
  ON DELETE CASCADE ON UPDATE CASCADE;
