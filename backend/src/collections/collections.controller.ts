import { Controller, Get, Inject } from '@nestjs/common';
import { Pool } from 'pg';
import { PG_POOL } from '../database/database.module';

// Curated collections feed Discover's hero carousel (§7.2) — admin-curated,
// never algorithmic in v1. Public endpoint (only active collections + active properties).
@Controller('collections')
export class CollectionsController {
  constructor(@Inject(PG_POOL) private db: Pool) {}

  // Public operational config (support + emergency contacts for stay screens).
  // Only whitelisted non-sensitive keys ever leave the server.
  @Get('public-config')
  async publicConfig() {
    const { rows } = await this.db.query(
      `SELECT key, value FROM platform_config WHERE key IN ('emergency_contact','support_contact')`);
    const out: any = {};
    for (const r of rows) out[r.key] = r.value;
    return out;
  }

  @Get()
  async list() {    const cols = (await this.db.query(`SELECT * FROM curated_collections WHERE is_active=true ORDER BY display_order`)).rows;
    for (const c of cols) {
      c.properties = (await this.db.query(
        `SELECT p.id, p.title, p.base_nightly_rate_kobo, p.average_rating, p.review_count, l.neighborhood,
          (SELECT url FROM property_media m WHERE m.property_id=p.id ORDER BY display_order LIMIT 1) AS photo
         FROM curated_collection_properties cp JOIN properties p ON p.id=cp.property_id JOIN locations l ON l.id=p.location_id
         WHERE cp.collection_id=$1 AND p.status='active' ORDER BY cp.display_order LIMIT 10`, [c.id])).rows;
    }
    return cols;
  }
}
