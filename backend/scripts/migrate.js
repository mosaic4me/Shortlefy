const fs = require('fs');
const path = require('path');
const { Client } = require('pg');
require('dotenv').config();

async function main() {
  const client = new Client({ connectionString: process.env.DATABASE_URL });
  await client.connect();
  const sql = fs.readFileSync(path.join(__dirname, '..', 'src', 'database', 'migrations', '001_core_schema.sql'), 'utf8');
  await client.query(sql);
  await client.end();
  console.log('migrate ok');
}
main().catch((e) => { console.error(e); process.exit(1); });
