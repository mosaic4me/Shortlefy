import { Body, Controller, Get, Inject, Param, Post, Req, UseGuards, ForbiddenException } from '@nestjs/common';
import { Pool } from 'pg';
import { PG_POOL } from '../database/database.module';
import { JwtGuard } from '../auth/jwt.guard';

// Messaging: guest<->owner (+support thread via booking-less conversation). Realtime via Socket.IO gateway below.
@Controller('conversations')
@UseGuards(JwtGuard)
export class MessagingController {
  constructor(@Inject(PG_POOL) private db: Pool) {}

  private async isAdmin(userId: string): Promise<boolean> {
    const u = (await this.db.query(`SELECT email FROM users WHERE id=$1`, [userId])).rows[0];
    const list = (process.env.ADMIN_EMAILS ?? '').split(',').map((s) => s.trim().toLowerCase()).filter(Boolean);
    if (u?.email && list.includes(u.email.toLowerCase())) return true;
    // Bootstrap escape hatch mirrors AdminController (dev only).
    return process.env.NODE_ENV !== 'production' && !process.env.ADMIN_EMAILS;
  }

  @Post()
  async open(@Req() req: any, @Body() b: { booking_id?: string; owner_profile_id: string }) {
    const guestId = req.user.sub;
    const { rows } = await this.db.query(
      `INSERT INTO conversations (booking_id, guest_id, owner_profile_id) VALUES ($1,$2,$3) RETURNING *`,
      [b.booking_id ?? null, guestId, b.owner_profile_id],
    );
    return rows[0];
  }

  // Guest↔support thread (§6.1): no booking, no owner — support picks these up
  // in the admin/dispute workspace by booking-less conversation.
  @Post('support')
  async openSupport(@Req() req: any, @Body() b: { body: string }) {
    const { rows } = await this.db.query(
      `INSERT INTO conversations (booking_id, guest_id, owner_profile_id) VALUES (NULL,$1,NULL) RETURNING *`, [req.user.sub]);
    if (b.body) await this.db.query(`INSERT INTO messages (conversation_id, sender_id, body) VALUES ($1,$2,$3)`, [rows[0].id, req.user.sub, b.body]);
    return rows[0];
  }

  // Guest↔owner thread for a booking (§7.5 active-stay contact): resolves the owner,
  // reuses an existing thread when present.
  @Post('for-booking')
  async forBooking(@Req() req: any, @Body() b: { booking_id: string }) {
    const bk = (await this.db.query(
      `SELECT b.guest_id, p.owner_profile_id FROM bookings b JOIN properties p ON p.id=b.property_id WHERE b.id=$1`, [b.booking_id])).rows[0];
    if (!bk || bk.guest_id !== req.user.sub) throw new ForbiddenException('not_your_booking');
    const existing = (await this.db.query(
      `SELECT * FROM conversations WHERE booking_id=$1 AND guest_id=$2 AND owner_profile_id=$3`, [b.booking_id, req.user.sub, bk.owner_profile_id])).rows[0];
    if (existing) return existing;
    const { rows } = await this.db.query(
      `INSERT INTO conversations (booking_id, guest_id, owner_profile_id) VALUES ($1,$2,$3) RETURNING *`,
      [b.booking_id, req.user.sub, bk.owner_profile_id],
    );
    return rows[0];
  }

  @Get('mine/list')
  async mine(@Req() req: any) {
    const owner = (await this.db.query(`SELECT id FROM owner_profiles WHERE user_id=$1`, [req.user.sub])).rows[0];
    const { rows } = await this.db.query(
      `SELECT c.*, (SELECT body FROM messages m WHERE m.conversation_id=c.id ORDER BY created_at DESC LIMIT 1) AS last_body
       FROM conversations c WHERE c.guest_id=$1 OR ($2 IS NOT NULL AND c.owner_profile_id=$2) ORDER BY c.created_at DESC`,
      [req.user.sub, owner?.id ?? null]);
    return rows;
  }

  @Get(':id/messages')
  async list(@Req() req: any, @Param('id') id: string) {
    const c = (await this.db.query(`SELECT * FROM conversations WHERE id=$1`, [id])).rows[0];
    if (!c) return [];
    if (c.owner_profile_id === null && c.booking_id === null) {
      const admin = await this.isAdmin(req.user.sub);
      if (c.guest_id !== req.user.sub && !admin) throw new ForbiddenException('not_party');
    } else if (c.owner_profile_id === null) {
      if (c.guest_id !== req.user.sub) throw new ForbiddenException('not_party');
    } else {
      const ownerUser = (await this.db.query(`SELECT user_id FROM owner_profiles WHERE id=$1`, [c.owner_profile_id])).rows[0];
      if (c.guest_id !== req.user.sub && ownerUser?.user_id !== req.user.sub) throw new ForbiddenException('not_party');
    }
    return (await this.db.query(`SELECT * FROM messages WHERE conversation_id=$1 ORDER BY created_at`, [id])).rows;
  }

  @Post(':id/messages')
  async send(@Req() req: any, @Param('id') id: string, @Body() b: { body?: string; attachment_url?: string }) {
    const c = (await this.db.query(`SELECT * FROM conversations WHERE id=$1`, [id])).rows[0];
    if (!c) throw new ForbiddenException('not_party');
    // Support ops: admins may answer booking-less support threads (§6.1 support).
    const isSupportThread = c.owner_profile_id === null && c.booking_id === null;
    const isAdmin = await this.isAdmin(req.user.sub);
    let other: string | null = null;
    if (isSupportThread && isAdmin) {
      other = c.guest_id; // reply goes to the guest
    } else if (c.owner_profile_id === null) {
      if (c.guest_id !== req.user.sub) throw new ForbiddenException('not_party'); // support replies via admin console
    } else {
      const ownerUser = (await this.db.query(`SELECT user_id FROM owner_profiles WHERE id=$1`, [c.owner_profile_id])).rows[0];
      if (c.guest_id !== req.user.sub && ownerUser?.user_id !== req.user.sub) throw new ForbiddenException('not_party');
      other = c.guest_id === req.user.sub ? ownerUser.user_id : c.guest_id;
    }
    const { rows } = await this.db.query(`INSERT INTO messages (conversation_id, sender_id, body, attachment_url) VALUES ($1,$2,$3,$4) RETURNING *`, [id, req.user.sub, b.body ?? null, b.attachment_url ?? null]);
    if (other) await this.db.query(`INSERT INTO notifications (user_id, channel, event, title, body, status) VALUES ($1,'in_app','new_message','New message',$2,'sent')`, [other, (b.body ?? '').slice(0, 120)]);
    return rows[0];
  }

  // Read receipts: mark all others' messages in the thread as read.
  @Post(':id/read')
  async markRead(@Req() req: any, @Param('id') id: string) {
    const c = (await this.db.query(`SELECT * FROM conversations WHERE id=$1`, [id])).rows[0];
    if (!c) throw new ForbiddenException('not_party');
    if (c.owner_profile_id === null) {
      if (c.guest_id !== req.user.sub) throw new ForbiddenException('not_party');
    } else {
      const ownerUser = (await this.db.query(`SELECT user_id FROM owner_profiles WHERE id=$1`, [c.owner_profile_id])).rows[0];
      if (c.guest_id !== req.user.sub && ownerUser?.user_id !== req.user.sub) throw new ForbiddenException('not_party');
    }
    await this.db.query(`UPDATE messages SET read_at=now() WHERE conversation_id=$1 AND sender_id<>$2 AND read_at IS NULL`, [id, req.user.sub]);
    return { ok: true };
  }
}
