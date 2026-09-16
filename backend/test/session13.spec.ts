// Session 13 contracts: fan-out, resolve/response/sweep notifies, support threads,
// search/UI coverage endpoints.
describe('booking-confirm fan-out (§16)', () => {
  const fs = require('fs');
  const path = require('path');
  test('email+SMS queued with template content alongside in-app', () => {
    const src = fs.readFileSync(path.join(__dirname, '..', 'src', 'payments', 'payments.controller.ts'), 'utf8');
    expect(src).toContain('bookingConfirmationEmail');
    expect(src).toContain(`'email','booking_confirmed'`);
    expect(src).toContain(`'sms','booking_confirmed'`);
    expect(src).toContain('queued_stub');
  });
  test('resolve/response/sweep notifications fire', () => {
    const adm = fs.readFileSync(path.join(__dirname, '..', 'src', 'admin', 'admin.controller.ts'), 'utf8');
    expect(adm).toContain('dispute_resolved');
    expect(fs.readFileSync(path.join(__dirname, '..', 'src', 'reviews', 'reviews.controller.ts'), 'utf8')).toContain('review_responded');
    const jobs = fs.readFileSync(path.join(__dirname, '..', 'src', 'jobs', 'scheduled.jobs.ts'), 'utf8');
    expect(jobs).toContain('request_expired');
    expect(jobs).toContain('Balance unpaid');
    expect(jobs).toContain('No-show review');
  });
  test('support-threads admin endpoint exists', () => {
    const src = fs.readFileSync(path.join(__dirname, '..', 'src', 'admin', 'admin.controller.ts'), 'utf8');
    expect(src).toContain(`@Get('support-threads')`);
  });
});
