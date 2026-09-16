-- Migration 004 — NDPA compliance (§15.4): explicit consent capture + deletion requests
ALTER TABLE users ADD COLUMN IF NOT EXISTS ndpa_consent_at TIMESTAMPTZ;
CREATE TABLE IF NOT EXISTS deletion_requests (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  status VARCHAR(20) NOT NULL DEFAULT 'open' CHECK (status IN ('open','handled')),
  requested_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  handled_at TIMESTAMPTZ
);
