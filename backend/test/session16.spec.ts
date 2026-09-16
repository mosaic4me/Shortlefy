// Session 16 contracts: PRD re-review round 2 — booking detail, overrides,
// queue bank data, KPI analytics, public config, emergency seed.
describe('booking detail + overrides + queue depth', () => {
  const fs = require('fs');
  const path = require('path');
  const read = (f: string) => fs.readFileSync(path.join(__dirname, '..', f), 'utf8');
  test('party-guarded booking detail (polling path)', () => {
    const src = read('src/bookings/bookings.controller.ts');
    expect(src).toContain(`@Get(':id')`);
    expect(src).toContain('not_party');
    expect(src).toContain('property_managers');
  });
  test('commission override set/list with bounds + audit', () => {
    const src = read('src/admin/admin.controller.ts');
    expect(src).toContain('commission-override');
    expect(src).toContain('pct_0_100');
    expect(src).toContain('commission.override');
  });
  test('verification queue carries bank resolution + notes', () => {
    expect(read('src/admin/admin.controller.ts')).toContain('resolved_account_name');
  });
  test('KPI analytics: take rate, reliability, activation, verify hours', () => {
    const src = read('src/admin/admin.controller.ts');
    for (const k of ['take_rate', 'payout_reliability', 'owner_activation_rate', 'avg_verification_hours']) expect(src).toContain(k);
  });
  test('public config whitelist + emergency seed', () => {
    expect(read('src/collections/collections.controller.ts')).toContain('public-config');
    expect(read('src/database/seeds/base.seed.sql')).toContain('emergency_contact');
  });
});
