import { Body, Controller, Get, Inject, Param, Post, Req, UseGuards } from '@nestjs/common';
import { Pool } from 'pg';
import { PG_POOL } from '../database/database.module';
import { JwtGuard } from '../auth/jwt.guard';

// Wishlist: saved properties organized into custom boards (guest-owned).
@Controller('wishlist')
@UseGuards(JwtGuard)
export class WishlistController {
  constructor(@Inject(PG_POOL) private db: Pool) {}

  @Get('boards')
  async boards(@Req() req: any) {
    const boards = (await this.db.query(`SELECT * FROM wishlist_boards WHERE guest_id=$1 ORDER BY created_at`, [req.user.sub])).rows;
    for (const b of boards) {
      b.items = (await this.db.query(
        `SELECT p.id, p.title, p.base_nightly_rate_kobo, l.neighborhood, (SELECT url FROM property_media m WHERE m.property_id=p.id ORDER BY display_order LIMIT 1) AS photo
         FROM wishlist_items w JOIN properties p ON p.id=w.property_id JOIN locations l ON l.id=p.location_id WHERE w.board_id=$1`, [b.id])).rows;
    }
    return boards;
  }

  @Post('boards')
  async createBoard(@Req() req: any, @Body() b: { title: string }) {
    const { rows } = await this.db.query(`INSERT INTO wishlist_boards (guest_id, title) VALUES ($1,$2) RETURNING *`, [req.user.sub, b.title]);
    return rows[0];
  }

  @Post('boards/:id/items')
  async addItem(@Req() req: any, @Param('id') id: string, @Body() b: { property_id: string }) {
    const own = (await this.db.query(`SELECT id FROM wishlist_boards WHERE id=$1 AND guest_id=$2`, [id, req.user.sub])).rows[0];
    if (!own) return { error: 'not_your_board' };
    await this.db.query(`INSERT INTO wishlist_items (board_id, property_id) VALUES ($1,$2) ON CONFLICT DO NOTHING`, [id, b.property_id]);
    return { ok: true };
  }

  @Post('boards/:id/remove')
  async removeItem(@Req() req: any, @Param('id') id: string, @Body() b: { property_id: string }) {
    const own = (await this.db.query(`SELECT id FROM wishlist_boards WHERE id=$1 AND guest_id=$2`, [id, req.user.sub])).rows[0];
    if (!own) return { error: 'not_your_board' };
    await this.db.query(`DELETE FROM wishlist_items WHERE board_id=$1 AND property_id=$2`, [id, b.property_id]);
    return { ok: true };
  }

  @Post('boards/:id/delete')
  async deleteBoard(@Req() req: any, @Param('id') id: string) {
    await this.db.query(`DELETE FROM wishlist_boards WHERE id=$1 AND guest_id=$2`, [id, req.user.sub]);
    return { ok: true };
  }
}
