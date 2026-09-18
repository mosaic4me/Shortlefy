// Session 21b contracts: enrichment batch — admin support reply, deletion UI,
// video tour, sign-out, mark-arrived, messaging tabs, collection sheet.
describe('support reply + deletion queue wiring', () => {
  const fs = require('fs');
  const path = require('path');
  const read = (f: string) => fs.readFileSync(path.join(__dirname, '..', f), 'utf8');
  test('admins can answer support threads (party check bypass with admin proof)', () => {
    const src = read('src/messaging/messaging.controller.ts');
    expect(src).toContain('isAdmin');
    expect(src).toContain('other = c.guest_id');
  });
  test('deletion list/handle/erase endpoints all exist', () => {
    const src = read('src/account/account.controller.ts');
    expect(src).toContain(`@Get()`);
    expect(src).toContain(`:id/handle`);
    expect(read('src/admin/admin.controller.ts')).toContain('deletion-requests/:id/erase');
  });
});

describe('guest enrichment markers', () => {
  const fs = require('fs');
  const path = require('path');
  const Ui = (p: string) => fs.readFileSync(path.join(__dirname, '..', '..', 'app', 'lib', p), 'utf8');
  test('tour player + collection sheet + sign-out present', () => {
    expect(Ui('guest/property_detail_screen.dart')).toContain('_TourPlayer');
    expect(Ui('guest/property_detail_screen.dart')).toContain('VideoPlayerController.networkUrl');
    expect(Ui('guest/discover_screen.dart')).toContain('_openCollection');
    expect(Ui('guest/profile_screen.dart')).toContain('Sign out');
  });
  test('owner mark-arrived + rejection reasons + messaging tab + admin deletion/support UI', () => {
    expect(Ui('owner/overview_screen.dart')).toContain('_markArrived');
    expect(Ui('owner/properties_screen.dart')).toContain('rejection_reason');
    expect(Ui('owner/owner_inbox_screen.dart')).toContain('Guest messages');
    expect(Ui('admin/admin_shell.dart')).toContain('Deletion requests');
    expect(Ui('admin/admin_shell.dart')).toContain('Reply as support');
  });
});
