const fs = require('fs');
const path = require('path');
const { Client } = require('pg');
require('dotenv').config();

// Idempotent runner: tracks applied files in schema_migrations and skips them,
// so `db:migrate` is safe to re-run on a live database after adding new files.
// Fresh databases apply everything in order, exactly as before.
async function main() {
  const client = new Client({ connectionString: process.env.DATABASE_URL });
  await client.connect();
  await client.query(`CREATE TABLE IF NOT EXISTS schema_migrations (filename TEXT PRIMARY KEY, applied_at TIMESTAMPTZ NOT NULL DEFAULT now())`);
  const done = new Set((await client.query(`SELECT filename FROM schema_migrations`)).rows.map((r) => r.filename));
  for (const f of ['001_core_schema.sql', '002_booking_decisions.sql', '003_wishlist.sql', '004_ndpa.sql', '005_media_caps.sql', '006_notes_support.sql', '007_bedrooms_language.sql', '008_withdrawal_pin.sql', '009_featured_requests.sql', '010_property_documents.sql', '011_otp_purpose.sql']) {
    if (done.has(f)) {
      console.log('skipped (applied)', f);
      continue;
    }
    const sql = fs.readFileSync(path.join(__dirname, '..', 'src', 'database', 'migrations', f), 'utf8');
    await client.query(sql);
    await client.query(`INSERT INTO schema_migrations (filename) VALUES ($1)`, [f]);
    console.log('migrated', f);
  }
  await client.end();
  console.log('migrate ok');
}
main().catch((e) => { console.error(e); process.exit(1); });
