const fs = require('fs');
const path = require('path');
const { Client } = require('pg');
require('dotenv').config();

async function main() {
  const client = new Client({ connectionString: process.env.DATABASE_URL });
  await client.connect();
  for (const f of ['001_core_schema.sql', '002_booking_decisions.sql', '003_wishlist.sql', '004_ndpa.sql', '005_media_caps.sql', '006_notes_support.sql', '007_bedrooms_language.sql', '008_withdrawal_pin.sql', '009_featured_requests.sql', '010_property_documents.sql', '011_otp_purpose.sql']) {
    const sql = fs.readFileSync(path.join(__dirname, '..', 'src', 'database', 'migrations', f), 'utf8');
    await client.query(sql);
    console.log('migrated', f);
  }
  await client.end();
  console.log('migrate ok');
}
main().catch((e) => { console.error(e); process.exit(1); });
