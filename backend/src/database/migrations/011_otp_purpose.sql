-- Session 32: OTP purpose column (login vs password-reset challenges must not
-- cross-talk) — backfilled to 'login' by the column default.
ALTER TABLE otp_challenges ADD COLUMN IF NOT EXISTS purpose VARCHAR(20) NOT NULL DEFAULT 'login';
