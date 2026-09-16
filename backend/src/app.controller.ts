import { Controller, Get, Inject } from '@nestjs/common';
import { Pool } from 'pg';
import { PG_POOL } from './database/database.module';

@Controller()
export class AppController {
  constructor(@Inject(PG_POOL) private db: Pool) {}

  @Get('health')
  async health() {
    try {
      await this.db.query('SELECT 1');
      return { ok: true, db: 'up' };
    } catch {
      return { ok: false, db: 'down' };
    }
  }
}
