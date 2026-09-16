-- Migration 002 — request-to-book decisions (§4.5/§7.4.5)
-- Owner must approve before a request-mode booking can proceed to payment.
ALTER TABLE bookings ADD COLUMN IF NOT EXISTS owner_decision VARCHAR(20)
  CHECK (owner_decision IN ('approved','declined'));
ALTER TABLE bookings ADD COLUMN IF NOT EXISTS owner_decided_at TIMESTAMPTZ;
-- Deposit/balance bookkeeping is already in 001 (deposit_amount_kobo, balance_due_at);
-- this index supports the balance-due sweep job.
CREATE INDEX IF NOT EXISTS idx_bookings_balance_due ON bookings(balance_due_at)
  WHERE payment_mode = 'deposit';
-- Wallet release uses available_at (supports long-stay 28-day splits seeded at check-in).
CREATE INDEX IF NOT EXISTS idx_wallet_available_at ON wallet_entries(status, available_at)
  WHERE status = 'pending';
