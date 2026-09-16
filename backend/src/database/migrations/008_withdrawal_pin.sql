-- Migration 008 — optional withdrawal PIN (server-verified, bcrypt hash)
ALTER TABLE users ADD COLUMN IF NOT EXISTS withdrawal_pin_hash TEXT;
