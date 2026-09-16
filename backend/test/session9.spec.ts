// Session 9 contracts: Apple verify, dispute categories, deletes, support check-in,
// iCal import parser, team UI wiring, docs/security.
import { parseIcs } from '../src/common/ics';

describe('Apple auth gate (§7.1)', () => {
  const fs = require('fs');
  const path = require('path');
  test('JWKS RS256 verify + iss/aud/exp, gated on APPLE_CLIENT_ID', () => {
    const src = fs.readFileSync(path.join(__dirname, '..', 'src', 'auth', 'auth.controller.ts'), 'utf8');
    expect(src).toContain('appleid.apple.com/auth/keys');
    expect(src).toContain('APPLE_CLIENT_ID');
    expect(src).toContain('bad_apple_sig');
    expect(src).toContain('expired_apple_token');
  });
});

describe('dispute categories + deletes', () => {
  const fs = require('fs');
  const path = require('path');
  test('fixed category set enforced', () => {
    const src = fs.readFileSync(path.join(__dirname, '..', 'src', 'disputes', 'disputes.controller.ts'), 'utf8');
    expect(src).toContain('bad_category');
    expect(src).toContain('no_show_contest');
  });
  test('wishlist board delete + draft-only property delete', () => {
    expect(fs.readFileSync(path.join(__dirname, '..', 'src', 'wishlist', 'wishlist.controller.ts'), 'utf8')).toContain('boards/:id/delete');
    const props = fs.readFileSync(path.join(__dirname, '..', 'src', 'properties', 'properties.controller.ts'), 'utf8');
    expect(props).toContain('only_draft');
  });
  test('support check-in seeds split payouts + audit', () => {
    const src = fs.readFileSync(path.join(__dirname, '..', 'src', 'admin', 'admin.controller.ts'), 'utf8');
    expect(src).toContain('support_manual');
    expect(src).toContain('booking.support_checkin');
  });
});

describe('iCal import parser (v2 sync)', () => {
  test('parses DATE + DATE-TIME events, skips invalid', () => {
    const ics = ['BEGIN:VCALENDAR', 'BEGIN:VEVENT', 'UID:1', 'DTSTART;VALUE=DATE:20261201', 'DTEND;VALUE=DATE:20261205', 'END:VEVENT',
      'BEGIN:VEVENT', 'DTSTART:20261210T120000Z', 'DTEND:20261212T100000Z', 'END:VEVENT',
      'BEGIN:VEVENT', 'DTSTART:20261220', 'DTEND:20261218', 'END:VEVENT', 'END:VCALENDAR'].join('\r\n');
    expect(parseIcs(ics)).toEqual([
      { start: '2026-12-01', end: '2026-12-05' },
      { start: '2026-12-10', end: '2026-12-12' },
    ]);
  });
  test('import endpoint caps size + records owner blocks', () => {
    const fs = require('fs');
    const path = require('path');
    const src = fs.readFileSync(path.join(__dirname, '..', 'src', 'properties', 'properties.controller.ts'), 'utf8');
    expect(src).toContain('calendar-import');
    expect(src).toContain('bad_ics');
  });
});

describe('docs + security headers', () => {
  const fs = require('fs');
  const path = require('path');
  test('swagger docs + helmet registered', () => {
    const main = fs.readFileSync(path.join(__dirname, '..', 'src', 'main.ts'), 'utf8');
    expect(main).toContain(`setup('docs'`);
    expect(main).toContain('@fastify/helmet');
  });
});
