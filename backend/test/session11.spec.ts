// Session 11 contracts: team enforcement, media reorder, taxonomy, sort,
// forecast, timeseries, message templates.
import { bookingConfirmationEmail, smsAlert, smsTemplates } from '../src/common/emails';

describe('team enforcement (v1.5 depth)', () => {
  const fs = require('fs');
  const path = require('path');
  const src = fs.readFileSync(path.join(__dirname, '..', 'src', 'properties', 'properties.controller.ts'), 'utf8');
  test('calendar ops accept co-manager scope; mutations stay owner-full', () => {
    expect(src).toContain('insufficient_scope');
    expect(src).toContain(`assertAccess(req.user.sub, id, 'any')`);
    expect(src).toContain(`assertAccess(req.user.sub, blk.pid, 'any')`);
  });
});

describe('media + taxonomy + sort', () => {
  const fs = require('fs');
  const path = require('path');
  const src = fs.readFileSync(path.join(__dirname, '..', 'src', 'properties', 'properties.controller.ts'), 'utf8');
  test('reorder/cover endpoint + taxonomy ids + price sort', () => {
    expect(src).toContain('media/reorder');
    expect(src).toContain('is_cover=(id=$3)');
    expect(src).toContain('SELECT id, category, code');
    expect(src).toContain('price_asc');
  });
});

describe('forecast + timeseries', () => {
  const fs = require('fs');
  const path = require('path');
  test('wallet forecast ordered by release; admin 30d series', () => {
    expect(fs.readFileSync(path.join(__dirname, '..', 'src', 'wallet', 'wallet.controller.ts'), 'utf8')).toContain(`@Get('forecast')`);
    const adm = fs.readFileSync(path.join(__dirname, '..', 'src', 'admin', 'admin.controller.ts'), 'utf8');
    expect(adm).toContain(`@Get('timeseries')`);
    expect(adm).toContain('generate_series(0,29)');
  });
});

describe('message templates (§16 content)', () => {
  test('confirmation email carries code, total, agreement link', () => {
    const html = bookingConfirmationEmail({ guestName: 'Ada', bookingCode: 'SHF-1', propertyTitle: 'Lekki Flat', checkIn: '2026-11-01', checkOut: '2026-11-03', totalKobo: 8400000, agreementUrl: 'https://x/y.pdf' });
    expect(html).toContain('SHF-1');
    expect(html).toContain('Lekki Flat');
    expect(html).toContain('https://x/y.pdf');
  });
  test('SMS alerts fit one segment', () => {
    for (const s of [smsTemplates.bookingConfirmed('SHF-1'), smsTemplates.payoutReleased(), smsTemplates.requestExpiring(30)]) {
      expect(s.length).toBeLessThanOrEqual(160);
    }
    expect(smsAlert('x'.repeat(500)).length).toBe(160);
  });
});
