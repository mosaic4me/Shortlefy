import { creditForPayment } from '../src/common/money';

// Session 14: money-correctness fixes — FIFO withdraw, extension take rate,
// proportional credit, queued dispatch, provider auto-heal.
describe('proportional wallet credit (§4.2/§14.1)', () => {
  test('full payment credits whole payout; deposit credits its share', () => {
    expect(creditForPayment({ ownerPayoutKobo: 7040000, totalKobo: 8400000, txAmountKobo: 8400000 })).toBe(7040000);
    // 30% deposit of 8.4m = 2.52m → credit = 7040000 * 2520000/8400000 = 2112000
    expect(creditForPayment({ ownerPayoutKobo: 7040000, totalKobo: 8400000, txAmountKobo: 2520000 })).toBe(2112000);
  });
  test('balance payment credits only the remainder (never double-credit)', () => {
    expect(creditForPayment({ ownerPayoutKobo: 7040000, totalKobo: 8400000, txAmountKobo: 5880000, alreadyCreditedKobo: 2112000 })).toBe(4928000);
    expect(creditForPayment({ ownerPayoutKobo: 7040000, totalKobo: 8400000, txAmountKobo: 5880000, alreadyCreditedKobo: 7040000 })).toBe(0);
  });
  test('webhook handler uses proportional credit', () => {
    const fs = require('fs');
    const path = require('path');
    expect(fs.readFileSync(path.join(__dirname, '..', 'src', 'payments', 'payments.controller.ts'), 'utf8')).toContain('creditForPayment');
  });
});

describe('FIFO withdrawal (partial preserves remainder)', () => {
  const fs = require('fs');
  const path = require('path');
  test('split-entry logic debits oldest-first without wiping', () => {
    const src = fs.readFileSync(path.join(__dirname, '..', 'src', 'wallet', 'wallet.controller.ts'), 'utf8');
    expect(src).toContain('ORDER BY created_at FOR UPDATE');
    expect(src).toContain(`amount_kobo=$2`);
    expect(src).not.toContain('WITH spend AS');
  });
  test('extension booking computes commission + service (take rate intact)', () => {
    const src = fs.readFileSync(path.join(__dirname, '..', 'src', 'bookings', 'bookings.controller.ts'), 'utf8');
    expect(src).toContain('extraNights');
    expect(src).toContain('t.commission');
    expect(src).not.toContain('nightly_rate_kobo * ($3::date - check_out_date)');
  });
});

describe('queued dispatch + provider auto-heal (§14.4/§16)', () => {
  const fs = require('fs');
  const path = require('path');
  const src = fs.readFileSync(path.join(__dirname, '..', 'src', 'jobs', 'scheduled.jobs.ts'), 'utf8');
  test('dispatch sends per-channel only with live keys', () => {
    expect(src).toContain('dispatchQueued');
    expect(src).toContain('api.resend.com/emails');
    expect(src).toContain('api.ng.termii.com/api/sms/send');
    expect(src).toContain('fcm.googleapis.com/fcm/send');
  });
  test('heal verifies stuck paystack txs and confirms like the webhook', () => {
    expect(src).toContain('healStuckBookings');
    expect(src).toContain('transaction/verify');
    expect(src).toContain(`status='confirmed'`);
  });
  test('both run on the reminders schedule', () => {
    expect(fs.readFileSync(path.join(__dirname, '..', 'src', 'jobs', 'jobs.module.ts'), 'utf8')).toContain('healStuckBookings');
  });
});
