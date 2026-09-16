-- Migration 007 — room composition detail (§7.6: bed types per room) + display language
CREATE TABLE IF NOT EXISTS property_bedrooms (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  property_id UUID NOT NULL REFERENCES properties(id) ON DELETE CASCADE,
  room_label VARCHAR(60) NOT NULL,
  bed_type VARCHAR(40) NOT NULL,
  ensuite BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
ALTER TABLE users ADD COLUMN IF NOT EXISTS display_language VARCHAR(5) NOT NULL DEFAULT 'en';
