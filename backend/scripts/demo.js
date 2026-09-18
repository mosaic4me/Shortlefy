const fs = require('fs');
const path = require('path');
const { Client } = require('pg');
require('dotenv').config();

// DEMO ONLY — loads clearly-labeled showcase inventory for on-device demos.
// Never part of migrations; never runs in production.
async function main() {
  const client = new Client({ connectionString: process.env.DATABASE_URL });
  await client.connect();
  const sql = fs.readFileSync(path.join(__dirname, '..', 'src', 'database', 'seeds', 'demo.seed.sql'), 'utf8');
  await client.query(sql);
  await client.end();
  console.log('demo seed ok');
}
main().catch((e) => { console.error(e); process.exit(1); });
