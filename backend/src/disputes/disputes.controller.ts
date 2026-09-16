import { Body, Controller, Inject, Post, Req, UseGuards, BadRequestException, ForbiddenException } from '@nestjs/common';
import { Pool } from 'pg';
import { PG_POOL } from '../database/database.module';
import { JwtGuard } from '../auth/jwt.guard';

// Dispute opening (§10.3/§15.3): guest- or owner-raised. Opening a dispute
// FREEZES the booking's wallet entries (status -> 'held') until admin resolves,
// and flips the booking to 'disputed'. Every resolution is audit-logged (admin controller).
@Controller('disputes')
@UseGuards(JwtGuard)
export class DisputesController {
  constructor(@Inject(PG_POOL) private db: Pool) {}

  @Post()
  async open(@Req() req: any, @Body() b: { booking_id: string; category: string; description: string }) {
    if (!b.booking_id || !b.category || !b.description) throw new BadRequestException('missing_fields');
    // Fixed category set (§10.3): guest misrepresented/safety, owner damage/no-show
    // contest, system no-check-in. Anything else is rejected, not free text.
    const allowed = ['misrepresented', 'safety_issue', 'property_damage', 'no_show_contest', 'no_check_in', 'other'];
    if (!allowed.includes(b.category)) throw new BadRequestException('bad_category');
    const bk = (await this.db.query(`SELECT b.*, p.owner_profile_id FROM bookings b JOIN properties p ON p.id=b.property_id WHERE b.id=$1`, [b.booking_id])).rows[0];
    if (!bk) throw new BadRequestException('not_found');
    const owner = (await this.db.query(`SELECT id FROM owner_profiles WHERE user_id=$1`, [req.user.sub])).rows[0];
    const isGuest = bk.guest_id === req.user.sub;
    const isOwner = !!owner && owner.id === bk.owner_profile_id;
    if (!isGuest && !isOwner) throw new ForbiddenException('not_party');
    const client = await this.db.connect();
    try {
      await client.query('BEGIN');
      const d = (await client.query(
        `INSERT INTO disputes (booking_id, raised_by, category, description) VALUES ($1,$2,$3,$4) RETURNING *`,
        [b.booking_id, isGuest ? 'guest' : 'owner', b.category, b.description])).rows[0];
      await client.query(
        `UPDATE wallet_entries SET status='held', held_reason=$2, updated_at=now() WHERE booking_id=$1 AND status IN ('pending','available')`,
        [b.booking_id, `dispute:${d.id}`]);
      await client.query(`UPDATE bookings SET status='disputed', updated_at=now() WHERE id=$1 AND status IN ('confirmed','checked_in')`, [b.booking_id]);
      const ownerUser = (await client.query(`SELECT user_id FROM owner_profiles WHERE id=$1`, [bk.owner_profile_id])).rows[0];
      await client.query(
        `INSERT INTO notifications (user_id, channel, event, title, body, status) VALUES ($1,'in_app','dispute_opened','Dispute opened','A dispute was opened on booking ${bk.booking_code}. Payout is frozen pending review.','sent'), ($2,'in_app','dispute_opened','Dispute opened','A dispute was opened on booking ${bk.booking_code}. Payout is frozen pending review.','sent')`,
        [bk.guest_id, ownerUser.user_id]);
      await client.query('COMMIT');
      return d;
    } catch (e) {
      await client.query('ROLLBACK');
      throw e;
    } finally {
      client.release();
    }
  }
}
