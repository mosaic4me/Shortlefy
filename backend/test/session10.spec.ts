// Session 10 contracts: deposit split fix, raw-body webhooks, transfer verify,
// collision retry, featured, search rank, back-to-draft, calendar feed, audit,
// password change, PATCH guards.
describe('deposit payment split (§4.4 fix)', () => {
  const fs = require('fs');
  const path = require('path');
  const src = fs.readFileSync(path.join(__dirname, '..', 'src', 'payments', 'payments.controller.ts'), 'utf8');
  test('pay-init charges deposit (not total) in deposit mode + balance endpoint', () => {
    expect(src).toContain(`bk.payment_mode === 'deposit'`);
    expect(src).toContain('deposit_amount_kobo');
    expect(src).toContain('pay-balance');
    expect(src).toContain(`'booking_balance'`);
  });
});

describe('webhook signature hardening (§14.5)', () => {
  const fs = require('fs');
  const path = require('path');
  test('raw body buffer used; transfers verified per-provider', () => {
    const main = fs.readFileSync(path.join(__dirname, '..', 'src', 'main.ts'), 'utf8');
    expect(main).toContain('fastify-raw-body');
    const src = fs.readFileSync(path.join(__dirname, '..', 'src', 'payments', 'payments.controller.ts'), 'utf8');
    expect(src).toContain('req.rawBody');
    expect(src).toContain('monnify-signature');
  });
  test('booking-code collisions retry (23505)', () => {
    const src = fs.readFileSync(path.join(__dirname, '..', 'src', 'bookings', 'bookings.controller.ts'), 'utf8');
    expect(src).toContain(`'23505'`);
  });
});

describe('session-10 feature batch', () => {
  const fs = require('fs');
  const path = require('path');
  const read = (f: string) => fs.readFileSync(path.join(__dirname, '..', f), 'utf8');
  test('featured requests table + rank-first search', () => {
    expect(read('src/database/migrations/009_featured_requests.sql')).toContain('featured_requests');
    expect(read('src/owners/owners.controller.ts')).toContain('featured-request');
    expect(read('src/admin/admin.controller.ts')).toContain('featured-requests');
    expect(read('src/properties/properties.controller.ts')).toContain('curated_collection_properties c WHERE');
  });
  test('back-to-draft, calendar feed, audit log, password change', () => {
    expect(read('src/properties/properties.controller.ts')).toContain('back-to-draft');
    expect(read('src/bookings/bookings.controller.ts')).toContain('owner/calendar');
    expect(read('src/admin/admin.controller.ts')).toContain(`@Get('audit-log')`);
    expect(read('src/account/account.controller.ts')).toContain('bad_current_password');
  });
  test('PATCH cross-field guards', () => {
    const src = read('src/properties/properties.controller.ts');
    expect(src).toContain('max_lt_min');
    expect(src).toContain('balance_window_1_30');
  });
});
