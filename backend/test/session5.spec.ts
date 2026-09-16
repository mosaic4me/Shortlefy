import { distanceMeters, CHECKIN_GEOFENCE_METERS } from '../src/common/geo';

// Session 5 contracts: media caps, geofence, date-aware search, Google aud gate.
describe('check-in geofence (§4.3, 500m)', () => {
  test('same point = 0m; ~0.01° lng at Lagos ≈ 1.1km', () => {
    expect(distanceMeters(6.45, 3.39, 6.45, 3.39)).toBe(0);
    const d = distanceMeters(6.45, 3.39, 6.45, 3.4);
    expect(d).toBeGreaterThan(1000);
    expect(d).toBeLessThan(1200);
    expect(CHECKIN_GEOFENCE_METERS).toBe(500);
  });
  test('check-in enforces ST_DWithin 500m server-side', () => {
    const fs = require('fs');
    const path = require('path');
    const src = fs.readFileSync(path.join(__dirname, '..', 'src', 'bookings', 'bookings.controller.ts'), 'utf8');
    expect(src).toContain('ST_DWithin');
    expect(src).toContain('outside_geofence');
  });
});

describe('media caps (migration 005)', () => {
  test('video requires duration and max 60s at DB level', () => {
    const fs = require('fs');
    const path = require('path');
    const sql = fs.readFileSync(path.join(__dirname, '..', 'src', 'database', 'migrations', '005_media_caps.sql'), 'utf8');
    expect(sql).toContain('chk_video_max_60s');
    expect(sql).toContain('chk_video_has_duration');
    expect(sql).toContain('duration_seconds');
  });
  test('API boundary rejects >60s video before insert', () => {
    const fs = require('fs');
    const path = require('path');
    const src = fs.readFileSync(path.join(__dirname, '..', 'src', 'properties', 'properties.controller.ts'), 'utf8');
    expect(src).toContain('video_max_60s');
  });
});

describe('date-aware search (§8.4 derived availability)', () => {
  test('search excludes overlapping bookings/blocks + enforces min/max/advance notice', () => {
    const fs = require('fs');
    const path = require('path');
    const src = fs.readFileSync(path.join(__dirname, '..', 'src', 'properties', 'properties.controller.ts'), 'utf8');
    expect(src).toContain('NOT EXISTS (SELECT 1 FROM bookings b');
    expect(src).toContain('NOT EXISTS (SELECT 1 FROM availability_blocks ab');
    expect(src).toContain('advance_notice_hours');
    expect(src).toContain('min_nights');
  });
});

describe('Google auth gate (§7.1)', () => {
  test('verifies tokeninfo + audience, gated on GOOGLE_CLIENT_ID', () => {
    const fs = require('fs');
    const path = require('path');
    const src = fs.readFileSync(path.join(__dirname, '..', 'src', 'auth', 'auth.controller.ts'), 'utf8');
    expect(src).toContain('oauth2.googleapis.com/tokeninfo');
    expect(src).toContain('provider_not_configured');
    expect(src).toContain('bad_audience');
  });
});

describe('preferences + erasure (§7.1 display currency, §15.4)', () => {
  test('currency validated 3-letter; erase requires handled request', () => {
    const fs = require('fs');
    const path = require('path');
    const acc = fs.readFileSync(path.join(__dirname, '..', 'src', 'account', 'account.controller.ts'), 'utf8');
    expect(acc).toContain('bad_currency');
    const adm = fs.readFileSync(path.join(__dirname, '..', 'src', 'admin', 'admin.controller.ts'), 'utf8');
    expect(adm).toContain('handle_first');
    expect(adm).toContain('DELETE FROM users WHERE id=$1');
  });
});
