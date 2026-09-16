import { Body, Controller, Get, Inject, Param, Post, Req, UseGuards, BadRequestException } from '@nestjs/common';
import { Pool } from 'pg';
import { PG_POOL } from '../database/database.module';
import { JwtGuard } from '../auth/jwt.guard';

// Reviews: verified-stay-only (§7.3) — guest can review ONLY a completed booking of theirs.
// Category breakdown: cleanliness/accuracy/communication/location/value.
@Controller('reviews')
export class ReviewsController {
  constructor(@Inject(PG_POOL) private db: Pool) {}

  @Get('property/:id')
  async forProperty(@Param('id') id: string) {
    return (await this.db.query(`SELECT * FROM reviews WHERE property_id=$1 ORDER BY created_at DESC`, [id])).rows;
  }

  @Post()
  @UseGuards(JwtGuard)
  async create(@Req() req: any, @Body() b: any) {
    const bk = (await this.db.query(`SELECT * FROM bookings WHERE id=$1`, [b.booking_id])).rows[0];
    if (!bk || bk.guest_id !== req.user.sub) throw new BadRequestException('not_your_booking');
    if (!['checked_in', 'completed'].includes(bk.status)) throw new BadRequestException('stay_not_completed');
    for (const k of ['cleanliness', 'accuracy', 'communication', 'location_rating', 'value']) {
      if (b[k] !== undefined && (+b[k] < 1 || +b[k] > 5)) throw new BadRequestException(`bad_${k}`);
    }
    const overall = (['cleanliness', 'accuracy', 'communication', 'location_rating', 'value'].reduce((s, k) => s + +(b[k] ?? 5), 0) / 5).toFixed(2);
    const { rows } = await this.db.query(
      `INSERT INTO reviews (booking_id, property_id, guest_id, cleanliness, accuracy, communication, location_rating, value, overall_rating, comment)
       VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10) ON CONFLICT (booking_id) DO NOTHING RETURNING *`,
      [b.booking_id, bk.property_id, req.user.sub, b.cleanliness ?? null, b.accuracy ?? null, b.communication ?? null, b.location_rating ?? null, b.value ?? null, overall, b.comment ?? null],
    );
    await this.db.query(
      `UPDATE properties SET review_count=(SELECT COUNT(*) FROM reviews WHERE property_id=$1), average_rating=(SELECT COALESCE(AVG(overall_rating),0) FROM reviews WHERE property_id=$1) WHERE id=$1`, [bk.property_id]);
    // Owner notification: review received, prompt to respond (§16).
    const ownerUser = (await this.db.query(
      `SELECT op.user_id FROM properties p JOIN owner_profiles op ON op.id=p.owner_profile_id WHERE p.id=$1`, [bk.property_id])).rows[0];
    if (ownerUser && rows.length) {
      await this.db.query(`INSERT INTO notifications (user_id, channel, event, title, body, status) VALUES ($1,'in_app','review_received','New review','A guest reviewed your property — tap to respond.','sent')`, [ownerUser.user_id]);
    }
    return rows.length ? rows[0] : { duplicate: true };
  }

  @Post(':id/respond')
  @UseGuards(JwtGuard)
  async respond(@Req() req: any, @Param('id') id: string, @Body() b: { response: string }) {
    const r = (await this.db.query(`SELECT r.*, p.owner_profile_id FROM reviews r JOIN properties p ON p.id=r.property_id WHERE r.id=$1`, [id])).rows[0];
    const owner = (await this.db.query(`SELECT id FROM owner_profiles WHERE user_id=$1`, [req.user.sub])).rows[0];
    if (!r || !owner || owner.id !== r.owner_profile_id) throw new BadRequestException('not_your_listing');
    const { rows } = await this.db.query(`UPDATE reviews SET owner_response=$2 WHERE id=$1 RETURNING *`, [id, b.response]);
    // Guest notification: host responded to your review.
    const review = (await this.db.query(`SELECT guest_id FROM reviews WHERE id=$1`, [id])).rows[0];
    if (review) await this.db.query(`INSERT INTO notifications (user_id, channel, event, title, body, status) VALUES ($1,'in_app','review_responded','Host responded','The host responded to your review.','sent')`, [review.guest_id]);
    return rows[0];
  }
}
