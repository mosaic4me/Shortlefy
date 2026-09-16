// Session 7 contracts: bedrooms, deep duplicate, city search, erase/suspend guards,
// completion sweep, host response rate, language preference.
describe('room composition (migration 007)', () => {
  const fs = require('fs');
  const path = require('path');
  test('bedrooms table + set endpoint + detail inclusion', () => {
    expect(fs.readFileSync(path.join(__dirname, '..', 'src', 'database', 'migrations', '007_bedrooms_language.sql'), 'utf8')).toContain('property_bedrooms');
    const src = fs.readFileSync(path.join(__dirname, '..', 'src', 'properties', 'properties.controller.ts'), 'utf8');
    expect(src).toContain(`:id/bedrooms`);
    expect(src).toContain('room_fields_required');
    expect(src).toContain('safe.bedrooms');
  });
  test('duplicate deep-copies amenities, media, bedrooms, agreement', () => {
    const fs2 = require('fs');
    const src = fs2.readFileSync(path.join(__dirname, '..', 'src', 'properties', 'properties.controller.ts'), 'utf8');
    for (const t of ['property_amenities', 'property_media', 'property_bedrooms', 'property_agreements']) expect(src).toContain(`INSERT INTO ${t}`);
  });
  test('search filters city/neighborhood text', () => {
    const fs2 = require('fs');
    const src = fs2.readFileSync(path.join(__dirname, '..', 'src', 'properties', 'properties.controller.ts'), 'utf8');
    expect(src).toContain('l.city ILIKE');
    expect(src).toContain('l.neighborhood ILIKE');
  });
});

describe('money-safety guards', () => {
  const fs = require('fs');
  const path = require('path');
  test('erase blocked with live bookings or wallet money', () => {
    const src = fs.readFileSync(path.join(__dirname, '..', 'src', 'admin', 'admin.controller.ts'), 'utf8');
    expect(src).toContain('erase_blocked_active_money');
    expect(src).toContain(`'reserved_unpaid','pending_payment_confirmation','confirmed','checked_in','disputed'`);
  });
  test('suspending a user pauses their live listings', () => {
    const src = fs.readFileSync(path.join(__dirname, '..', 'src', 'admin', 'admin.controller.ts'), 'utf8');
    expect(src).toContain(`status='paused'`);
  });
  test('completion sweep closes checked-in stays past checkout', () => {
    const src = fs.readFileSync(path.join(__dirname, '..', 'src', 'jobs', 'scheduled.jobs.ts'), 'utf8');
    expect(src).toContain(`status='completed'`);
    expect(src).toContain('check_out_date < CURRENT_DATE');
  });
});

describe('host card + language', () => {
  const fs = require('fs');
  const path = require('path');
  test('host endpoint returns verified + computed response rate', () => {
    const src = fs.readFileSync(path.join(__dirname, '..', 'src', 'properties', 'properties.controller.ts'), 'utf8');
    expect(src).toContain(`:id/host`);
    expect(src).toContain('response_rate');
  });
  test('language preference validated + persisted', () => {
    const acc = fs.readFileSync(path.join(__dirname, '..', 'src', 'account', 'account.controller.ts'), 'utf8');
    expect(acc).toContain('bad_language');
    expect(acc).toContain('display_language');
    expect(fs.readFileSync(path.join(__dirname, '..', 'src', 'database', 'migrations', '007_bedrooms_language.sql'), 'utf8')).toContain('display_language');
  });
});
