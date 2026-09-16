-- Migration 006 — verification request-info notes (§10.1) + support threads (nullable owner)
ALTER TABLE conversations ALTER COLUMN owner_profile_id DROP NOT NULL;
CREATE TABLE IF NOT EXISTS verification_notes (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  target_type VARCHAR(20) NOT NULL CHECK (target_type IN ('owner','property')),
  target_id UUID NOT NULL,
  admin_user_id UUID REFERENCES users(id),
  body TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_vnotes_target ON verification_notes(target_type, target_id);
