-- Migration 005 — media duration caps (§8.3: reels max 60s, server-enforced at API boundary)
ALTER TABLE property_media ADD COLUMN IF NOT EXISTS duration_seconds INT;
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'chk_video_has_duration') THEN
    ALTER TABLE property_media ADD CONSTRAINT chk_video_has_duration
      CHECK (media_type = 'photo' OR duration_seconds IS NOT NULL);
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'chk_video_max_60s') THEN
    ALTER TABLE property_media ADD CONSTRAINT chk_video_max_60s
      CHECK (media_type = 'photo' OR duration_seconds <= 60);
  END IF;
END $$;
