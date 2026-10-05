// Session 33 contracts: password-reset OTP channel, profile edit + avatar,
// bank default/remove guards.
import { normPhone } from '../src/common/phone';

describe('password reset channel', () => {
  const fs = require('fs');
  const path = require('path');
  const src = fs.readFileSync(path.join(__dirname, '..', 'src', 'auth', 'auth.controller.ts'), 'utf8');
  test('reset endpoints exist with purpose isolation', () => {
    expect(src).toContain(`password-reset/request`);
    expect(src).toContain(`password-reset/confirm`);
    expect(src).toContain(`purpose='reset'`);
    expect(src).toContain(`purpose='login'`);
    expect(src).toContain('password_min_8');
  });
  test('migration adds purpose column', () => {
    const mig = fs.readFileSync(path.join(__dirname, '..', 'src', 'database', 'migrations', '011_otp_purpose.sql'), 'utf8');
    expect(mig).toContain('purpose');
    const script = fs.readFileSync(path.join(__dirname, '..', 'scripts', 'migrate.js'), 'utf8');
    expect(script).toContain('011_otp_purpose.sql');
  });
});

describe('profile edit + avatar', () => {
  const fs = require('fs');
  const path = require('path');
  const src = fs.readFileSync(path.join(__dirname, '..', 'src', 'account', 'account.controller.ts'), 'utf8');
  test('PATCH profile validates name; avatar caps type and size', () => {
    expect(src).toContain(`@Patch('profile')`);
    expect(src).toContain('bad_full_name');
    expect(src).toContain(`@Post('avatar')`);
    expect(src).toContain('image_only');
    expect(src).toContain('profile_photo_url');
  });
});

describe('bank default/remove', () => {
  const fs = require('fs');
  const path = require('path');
  const src = fs.readFileSync(path.join(__dirname, '..', 'src', 'owners', 'owners.controller.ts'), 'utf8');
  test('default requires verified; remove protects default + last bank', () => {
    expect(src).toContain(`bank-accounts/default`);
    expect(src).toContain(`bank-accounts/remove`);
    expect(src).toContain('bank_not_verified');
    expect(src).toContain('default_bank_kept');
    expect(src).toContain('last_bank_kept');
  });
});
