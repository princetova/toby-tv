-- Keep the active Mux text track available while its replacement is prepared.
ALTER TABLE "caption_tracks"
  ADD COLUMN "replacement_mux_track_id" VARCHAR(255),
  ADD COLUMN "replacement_passthrough" VARCHAR(80),
  ADD COLUMN "replacement_status" "CaptionTrackStatus",
  ADD COLUMN "replacement_storage_key" VARCHAR(200),
  ADD COLUMN "replacement_mime_type" VARCHAR(40),
  ADD COLUMN "replacement_file_size_bytes" INTEGER;

CREATE UNIQUE INDEX "caption_tracks_replacement_mux_track_id_key"
  ON "caption_tracks"("replacement_mux_track_id");
CREATE UNIQUE INDEX "caption_tracks_replacement_passthrough_key"
  ON "caption_tracks"("replacement_passthrough");
CREATE UNIQUE INDEX "caption_tracks_replacement_storage_key_key"
  ON "caption_tracks"("replacement_storage_key");
