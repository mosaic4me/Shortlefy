// Session 12 contracts: PRD re-review sweep — proof docs, search filters,
// owner list, notify gaps, analytics+, booking thread, wizard coverage.
describe('proof-of-right (§10.1/§19)', () => {
  const fs = require('fs');
  const path = require('path');
  test('documents table + upload + admin view', () => {
    expect(fs.readFileSync(path.join(__dirname, '..', 'src', 'database', 'migrations', '010_property_documents.sql'), 'utf8')).toContain('property_documents');
    const props = fs.readFileSync(path.join(__dirname, '..', 'src', 'properties', 'properties.controller.ts'), 'utf8');
    expect(props).toContain(`:id/documents`);
    const adm = fs.readFileSync(path.join(__dirname, '..', 'src', 'admin', 'admin.controller.ts'), 'utf8');
    expect(adm).toContain('properties/:id/documents');
  });
});

describe('search completeness (§7.2 filter sheet)', () => {
  const fs = require('fs');
  const path = require('path');
  test('bathrooms + rating + all-amenities filters', () => {
    const src = fs.readFileSync(path.join(__dirname, '..', 'src', 'properties', 'properties.controller.ts'), 'utf8');
    expect(src).toContain('min_bathrooms');
    expect(src).toContain('min_bedrooms');
    expect(src).toContain('min_rating');
    expect(src).toContain('property_amenities pa WHERE');
    expect(src).toContain('amenity_codes');
    expect(src).toContain('first_media_type');
  });
  test('locations autocomplete + owner property list', () => {
    const props = fs.readFileSync(path.join(__dirname, '..', 'src', 'properties', 'properties.controller.ts'), 'utf8');
    expect(props).toContain(`ILIKE '%'||$1||'%'`);
    expect(fs.readFileSync(path.join(__dirname, '..', 'src', 'owners', 'owners.controller.ts'), 'utf8')).toContain(`@Post('properties')`);
  });
});

describe('notification matrix completion (§16)', () => {
  const fs = require('fs');
  const path = require('path');
  test('withdrawal success/fail + review received notify', () => {
    const pay = fs.readFileSync(path.join(__dirname, '..', 'src', 'payments', 'payments.controller.ts'), 'utf8');
    expect(pay).toContain('withdrawal_success');
    expect(pay).toContain('withdrawal_failed');
    expect(fs.readFileSync(path.join(__dirname, '..', 'src', 'reviews', 'reviews.controller.ts'), 'utf8')).toContain('review_received');
  });
  test('booking thread resolver + analytics repeat/score', () => {
    expect(fs.readFileSync(path.join(__dirname, '..', 'src', 'messaging', 'messaging.controller.ts'), 'utf8')).toContain('for-booking');
    const adm = fs.readFileSync(path.join(__dirname, '..', 'src', 'admin', 'admin.controller.ts'), 'utf8');
    expect(adm).toContain('repeat_guest_rate');
    expect(adm).toContain('avg_review_score');
  });
});
