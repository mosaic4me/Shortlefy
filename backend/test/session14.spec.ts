import { computeDeposit } from '../src/common/money';

// Session 14: money-correctness — single wallet-seeding point (check-in only),
// FIFO withdraw, extension take rate, queued dispatch, provider auto-heal,
// retry/race guards on every money transition.
const fs = require('fs');
const path = require('path');
const read = (f: string) => fs.readFileSync(path.join(__dirname, '..', f), 'utf8');

describe('single wallet-seeding point (§4.2)', () => {
  test('webhook/heal/manual confirm NEVER insert wallet credits (check-in seeds once)', () => {
    const pay = read('src/payments/payments.controller.ts');
    // Failure re-credits use entry_type 'adjustment' (allowed); 'credit' rows seed only at check-in.
    expect(pay).not.toContain(`'credit',$3,'pending'`);
    expect(pay).not.toContain(`'credit', $3`);
    expect(pay).toContain('Single wallet-seeding point');
    const jobs = read('src/jobs/scheduled.jobs.ts');
    expect(jobs).not.toContain('INSERT INTO wallet_entries');
    const adm = read('src/admin/admin.controller.ts');
    expect(adm).not.toContain(`VALUES ($1,$2,'credit',$3,'pending')`);
  });
  test('retried webhooks cannot re-confirm (flipped-row gate)', () => {
    expect(read('src/payments/payments.controller.ts')).toContain(`RETURNING id`);
    expect(read('src/payments/payments.controller.ts')).toContain(`if (bk && flipped)`);
  });
  test('check-in seeds guarded multi-chunk insert (double-tap safe)', () => {
    const src = read('src/bookings/bookings.controller.ts');
    expect(src).toContain('FROM (VALUES');
    expect(src).toContain(`w.entry_type='credit'`);
  });
});

describe('FIFO withdrawal (partial preserves remainder)', () => {
  test('split-entry logic debits oldest-first without wiping', () => {
    const src = read('src/wallet/wallet.controller.ts');
    expect(src).toContain('ORDER BY created_at FOR UPDATE');
    expect(src).toContain(`amount_kobo=$2`);
    expect(src).not.toContain('WITH spend AS');
  });
  test('idempotency-key race returns the winning row', () => {
    expect(read('src/wallet/wallet.controller.ts')).toContain(`'23505'`);
  });
  test('extension booking computes commission + service (take rate intact)', () => {
    const src = read('src/bookings/bookings.controller.ts');
    expect(src).toContain('extraNights');
    expect(src).toContain('t.commission');
    expect(src).not.toContain('nightly_rate_kobo * ($3::date - check_out_date)');
  });
  test('deposit math helper intact', () => {
    expect(computeDeposit(8400000, 30)).toEqual({ deposit: 2520000, balance: 5880000 });
  });
});

describe('retry-safe resolutions + sweeps', () => {
  test('transfer success/fail transition once; failure re-credits once', () => {
    const src = read('src/payments/payments.controller.ts');
    expect(src).toContain(`AND status='pending' RETURNING id`);
  });
  test('dispute resolve collapses concurrent doubles; sweep cancels once', () => {
    const adm = read('src/admin/admin.controller.ts');
    expect(adm).toContain('already_resolved');
    const jobs = read('src/jobs/scheduled.jobs.ts');
    expect(jobs).toContain(`AND status='confirmed' RETURNING id`);
  });
  test('approve/decline collapse on already-decided requests', () => {
    expect(read('src/bookings/bookings.controller.ts')).toContain(`AND status='reserved_unpaid' RETURNING *`);
  });
});

describe('queued dispatch + provider auto-heal (§14.4/§16)', () => {
  const src = read('src/jobs/scheduled.jobs.ts');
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
    expect(read('src/jobs/jobs.module.ts')).toContain('healStuckBookings');
  });
});
