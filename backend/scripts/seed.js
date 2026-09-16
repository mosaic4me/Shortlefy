const fs = require('fs');
const path = require('path');
const { Client } = require('pg');
require('dotenv').config();

async function main() {
  const client = new Client({ connectionString: process.env.DATABASE_URL });
  await client.connect();
  for (const f of ['amenities.seed.sql', 'base.seed.sql']) {
    const sql = fs.readFileSync(path.join(__dirname, '..', 'src', 'database', 'seeds', f), 'utf8');
    await client.query(sql);
    console.log('seeded', f);
  }
  await client.end();
}
main().catch((e) => { console.error(e); process.exit(1); });
