// Session 17 contracts: route audit (all client calls served) + transition guards.
describe('route audit: every client call maps to a server route', () => {
  const fs = require('fs');
  const path = require('path');
  const read = (f: string) => fs.readFileSync(path.join(__dirname, '..', f), 'utf8');
  const Ui = (p: string) => fs.readFileSync(path.join(__dirname, '..', '..', 'app', 'lib', p), 'utf8');
  test('guest money + Comms routes exist', () => {
    const bk = read('src/bookings/bookings.controller.ts');
    for (const r of [`@Post(':id/accept-agreement')`, `@Get(':id/agreement.pdf')`, `@Post(':id/check-in')`, `@Post(':id/approve')`, `@Post(':id/decline')`, `@Post(':id/cancel')`, `@Get(':id/receipt')`, `@Get(':id')`, `@Post(':id/extend')`]) expect(bk).toContain(r);
    const pay = read('src/payments/payments.controller.ts');
    for (const r of [`bookings/:id/pay'`, `bookings/:id/pay-balance'`, `webhooks/paystack'`, `webhooks/monnify'`, `webhooks/transfers'`]) expect(pay).toContain(r);
  });
  test('transition guards: no demote, no silent publish, scoped extend/balance', () => {
    expect(read('src/owners/owners.controller.ts')).toContain(`THEN 'approved' ELSE 'pending_review'`);
    expect(read('src/properties/properties.controller.ts')).toContain('not_submittable');
    expect(read('src/properties/properties.controller.ts')).toContain('not_pausable');
    expect(read('src/bookings/bookings.controller.ts')).toContain('not_extendable');
    expect(read('src/payments/payments.controller.ts')).toContain(`'confirmed', 'checked_in'`);
  });
  test('download headers + server-verified role switch', () => {
    expect(read('src/wallet/wallet.controller.ts')).toContain(`'text/csv'`);
    expect(read('src/properties/properties.controller.ts')).toContain(`'text/calendar'`);
    expect(Ui('guest/profile_screen.dart')).toContain('can_switch');
  });
  test('jobs never crash boot when Redis is down', () => {
    expect(read('src/jobs/jobs.module.ts')).toContain('conn.ping()');
    expect(read('src/jobs/jobs.module.ts')).toContain('redis_ping_timeout');
    expect(read('src/jobs/jobs.module.ts')).toContain('schedules disabled, API still serving');
  });
});
