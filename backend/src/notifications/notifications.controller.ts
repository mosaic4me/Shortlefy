import { Controller, Get, Inject, Post, Body, Req, UseGuards } from '@nestjs/common';
import { Pool } from 'pg';
import { PG_POOL } from '../database/database.module';
import { JwtGuard } from '../auth/jwt.guard';

// Notifications matrix §16. Channels: push (FCM), email (Resend), sms (Termii), in_app.
// Without live keys, push/email/sms queue as `queued_stub` — never silently dropped.
@Controller('notifications')
@UseGuards(JwtGuard)
export class NotificationsController {
  constructor(@Inject(PG_POOL) private db: Pool) {}

  @Get('mine')
  async mine(@Req() req: any) {
    return (await this.db.query(`SELECT * FROM notifications WHERE user_id=$1 ORDER BY created_at DESC LIMIT 100`, [req.user.sub])).rows;
  }

  @Post('device-token')
  async deviceToken(@Req() req: any, @Body() b: { token: string; platform: string }) {
    // Stored in notifications.data convention via in_app row (v1 simple registry; FCM topic per user).
    await this.db.query(`INSERT INTO notifications (user_id, channel, event, title, body, data, status) VALUES ($1,'push','device_registered','Device registered',$2,$3,'sent')`,
      [req.user.sub, b.platform, JSON.stringify({ token: b.token })]);
    return { ok: true, stub: !process.env.FCM_SERVER_KEY };
  }
}
