-- Migration 009 — featured placement requests (v1.5 monetization precursor: request +
-- admin approval into a curated collection; provider charging lands with live keys)
CREATE TABLE IF NOT EXISTS featured_requests (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  property_id UUID NOT NULL REFERENCES properties(id) ON DELETE CASCADE,
  owner_profile_id UUID NOT NULL REFERENCES owner_profiles(id) ON DELETE CASCADE,
  status VARCHAR(20) NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','approved','rejected')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  decided_at TIMESTAMPTZ
);
