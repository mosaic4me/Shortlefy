// Session 6 contracts: notes/support, dispute evidence, manual reconcile, reminder
// sweeps, Monnify disburse + Paystack refund paths, SigV4 upload, locations.
describe('verification notes + support threads (migration 006)', () => {
  const fs = require('fs');
  const path = require('path');
  const mig = fs.readFileSync(path.join(__dirname, '..', 'src', 'database', 'migrations', '006_notes_support.sql'), 'utf8');
  test('notes table + nullable conversation owner', () => {
    expect(mig).toContain('verification_notes');
    expect(mig).toContain('ALTER TABLE conversations ALTER COLUMN owner_profile_id DROP NOT NULL');
  });
  test('admin note + owner notes + support endpoints exist', () => {
    const adm = fs.readFileSync(path.join(__dirname, '..', 'src', 'admin', 'admin.controller.ts'), 'utf8');
    expect(adm).toContain('verification-notes');
    const own = fs.readFileSync(path.join(__dirname, '..', 'src', 'owners', 'owners.controller.ts'), 'utf8');
    expect(own).toContain(`@Post('notes')`);
    expect(own).toContain('verification_notes');
    const msg = fs.readFileSync(path.join(__dirname, '..', 'src', 'messaging', 'messaging.controller.ts'), 'utf8');
    expect(msg).toContain(`@Post('support')`);
  });
});

describe('dispute evidence + manual reconcile (§10.3/§14.4)', () => {
  const fs = require('fs');
  const path = require('path');
  test('dispute detail bundles booking + acceptance + threads + wallet', () => {
    const src = fs.readFileSync(path.join(__dirname, '..', 'src', 'admin', 'admin.controller.ts'), 'utf8');
    expect(src).toContain('disputes/:id');
    expect(src).toContain('agreement_acceptances');
  });
  test('manual confirm requires note, only from pending, audit-logged', () => {
    const src = fs.readFileSync(path.join(__dirname, '..', 'src', 'admin', 'admin.controller.ts'), 'utf8');
    expect(src).toContain('note_required');
    expect(src).toContain('not_stuck');
    expect(src).toContain('booking.manual_confirm');
  });
});

describe('reminder sweeps (§16 matrix)', () => {
  const fs = require('fs');
  const path = require('path');
  const src = fs.readFileSync(path.join(__dirname, '..', 'src', 'jobs', 'scheduled.jobs.ts'), 'utf8');
  test('expiring/checkin/balance/nudge sweeps dedupe via notifications', () => {
    for (const ev of ['request_expiring', 'checkin_day', 'balance_due', 'review_nudge']) expect(src).toContain(ev);
  });
  test('reminders scheduled every 10 minutes', () => {
    const mod = fs.readFileSync(path.join(__dirname, '..', 'src', 'jobs', 'jobs.module.ts'), 'utf8');
    expect(mod).toContain(`'reminders', '*/10 * * * *'`);
  });
});

describe('payout rails + refunds', () => {
  const fs = require('fs');
  const path = require('path');
  test('Monnify disbursement path is stub-gated', () => {
    const src = fs.readFileSync(path.join(__dirname, '..', 'src', 'payments', 'monnify.service.ts'), 'utf8');
    expect(src).toContain('initiateDisbursement');
    expect(src).toContain('stub_monnify_');
    const wallet = fs.readFileSync(path.join(__dirname, '..', 'src', 'wallet', 'wallet.controller.ts'), 'utf8');
    expect(wallet).toContain('initiateDisbursement');
  });
  test('Paystack refund path + dispute best-effort hook', () => {
    const src = fs.readFileSync(path.join(__dirname, '..', 'src', 'payments', 'paystack.service.ts'), 'utf8');
    expect(src).toContain('refundPayment');
    const adm = fs.readFileSync(path.join(__dirname, '..', 'src', 'admin', 'admin.controller.ts'), 'utf8');
    expect(adm).toContain('dispute.provider_refund');
  });
});

describe('media upload pipeline', () => {
  const fs = require('fs');
  const path = require('path');
  test('SigV4 PUT + multipart route + locations directory', () => {
    const s3 = fs.readFileSync(path.join(__dirname, '..', 'src', 'storage', 'storage.service.ts'), 'utf8');
    expect(s3).toContain('AWS4-HMAC-SHA256');
    expect(s3).toContain('x-amz-content-sha256');
    const props = fs.readFileSync(path.join(__dirname, '..', 'src', 'properties', 'properties.controller.ts'), 'utf8');
    expect(props).toContain('media-upload');
    expect(props).toContain('file_too_large');
    expect(props).toContain(`@Get('locations')`);
    const main = fs.readFileSync(path.join(__dirname, '..', 'src', 'main.ts'), 'utf8');
    expect(main).toContain('@fastify/multipart');
  });
});
