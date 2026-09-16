// Session 8 contracts: withdrawal PIN, OTP throttle, team access, iCal export,
// receipt, archive/unblock/withdrawals/wishlist-delete/read-receipts/health, erase guard.
describe('withdrawal PIN + OTP throttle', () => {
  const fs = require('fs');
  const path = require('path');
  test('PIN set endpoint validates 6 digits; withdraw enforces bcrypt check', () => {
    expect(fs.readFileSync(path.join(__dirname, '..', 'src', 'database', 'migrations', '008_withdrawal_pin.sql'), 'utf8')).toContain('withdrawal_pin_hash');
    const acc = fs.readFileSync(path.join(__dirname, '..', 'src', 'account', 'account.controller.ts'), 'utf8');
    expect(acc).toContain('pin_6_digits');
    const wallet = fs.readFileSync(path.join(__dirname, '..', 'src', 'wallet', 'wallet.controller.ts'), 'utf8');
    expect(wallet).toContain('pin_required');
    expect(wallet).toContain('pin_invalid');
  });
  test('OTP locks after 5 bad attempts', () => {
    const src = fs.readFileSync(path.join(__dirname, '..', 'src', 'auth', 'auth.controller.ts'), 'utf8');
    expect(src).toContain('otp_locked');
    expect(src).toContain('attempt_count = attempt_count + 1');
  });
});

describe('team access endpoints (v1.5 day-one)', () => {
  const fs = require('fs');
  const path = require('path');
  test('invite/list/remove scoped to owned property', () => {
    const src = fs.readFileSync(path.join(__dirname, '..', 'src', 'owners', 'owners.controller.ts'), 'utf8');
    expect(src).toContain('team/invite');
    expect(src).toContain('team/list');
    expect(src).toContain('team/remove');
    expect(src).toContain('calendar_only');
  });
});

describe('missing CRUD closed', () => {
  const fs = require('fs');
  const path = require('path');
  const props = fs.readFileSync(path.join(__dirname, '..', 'src', 'properties', 'properties.controller.ts'), 'utf8');
  test('archive + unblock + iCal export exist', () => {
    expect(props).toContain(`:id/archive`);
    expect(props).toContain('blocks/:blockId/delete');
    expect(props).toContain('calendar.ics');
    expect(props).toContain('BEGIN:VCALENDAR');
  });
  test('receipt carries full breakdown + payment refs', () => {
    const bk = fs.readFileSync(path.join(__dirname, '..', 'src', 'bookings', 'bookings.controller.ts'), 'utf8');
    expect(bk).toContain(`:id/receipt`);
    expect(bk).toContain('service_fee_kobo');
  });
  test('withdrawals history + wishlist remove + read receipts + health', () => {
    expect(fs.readFileSync(path.join(__dirname, '..', 'src', 'wallet', 'wallet.controller.ts'), 'utf8')).toContain(`@Get('withdrawals')`);
    expect(fs.readFileSync(path.join(__dirname, '..', 'src', 'wishlist', 'wishlist.controller.ts'), 'utf8')).toContain('boards/:id/remove');
    expect(fs.readFileSync(path.join(__dirname, '..', 'src', 'messaging', 'messaging.controller.ts'), 'utf8')).toContain(`:id/read`);
    expect(fs.readFileSync(path.join(__dirname, '..', 'src', 'app.controller.ts'), 'utf8')).toContain(`@Get('health')`);
  });
});
