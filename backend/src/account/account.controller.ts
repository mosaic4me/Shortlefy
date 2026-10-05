import { Body, Controller, Get, Inject, Param, Patch, Post, Req, UseGuards, BadRequestException } from '@nestjs/common';
import { Pool } from 'pg';
import { PG_POOL } from '../database/database.module';
import { JwtGuard } from '../auth/jwt.guard';
import { StorageService } from '../storage/storage.service';

// NDPA (§15.4): consent captured at signup; retention = active account + compliance
// window; deletion-request flow. ID-document purge on handled deletion is executed
// by this endpoint (identity_* fields nulled); full row delete on admin confirm.
@Controller('account')
@UseGuards(JwtGuard)
export class AccountController {
  constructor(@Inject(PG_POOL) private db: Pool, private storage: StorageService) {}

  @Post('deletion-request')
  async requestDeletion(@Req() req: any) {
    const existing = (await this.db.query(`SELECT id FROM deletion_requests WHERE user_id=$1 AND status='open'`, [req.user.sub])).rows[0];
    if (existing) return existing;
    const { rows } = await this.db.query(`INSERT INTO deletion_requests (user_id) VALUES ($1) RETURNING *`, [req.user.sub]);
    return rows[0];
  }

  @Get('deletion-request')
  async myRequest(@Req() req: any) {
    return (await this.db.query(`SELECT * FROM deletion_requests WHERE user_id=$1 ORDER BY requested_at DESC LIMIT 1`, [req.user.sub])).rows[0] ?? null;
  }

  // Display currency is cosmetic only; all charges are NGN (§7.1).
  @Get('me')
  async me(@Req() req: any) {
    return (await this.db.query(`SELECT id, phone_number, email, full_name, profile_photo_url, display_currency, display_language, identity_status FROM users WHERE id=$1`, [req.user.sub])).rows[0];
  }

  // Display-name edit (profile screen). Trimmed, 2–80 chars, never blank.
  @Patch('profile')
  async editProfile(@Req() req: any, @Body() b: { full_name?: string }) {
    const name = (b.full_name ?? '').trim();
    if (!name || name.length < 2 || name.length > 80) throw new BadRequestException('bad_full_name');
    const { rows } = await this.db.query(
      `UPDATE users SET full_name=$2, updated_at=now() WHERE id=$1 RETURNING id, full_name, profile_photo_url`,
      [req.user.sub, name]);
    return rows[0];
  }

  // Avatar upload (multipart, photo ≤5MB) → MinIO/S3 → users.profile_photo_url.
  @Post('avatar')
  async uploadAvatar(@Req() req: any) {
    const file = await req.file?.();
    if (!file) throw new BadRequestException('file_required');
    const buf: Buffer = await file.toBuffer();
    if (buf.length > 5 * 1024 * 1024) throw new BadRequestException('file_too_large');
    if (!/^image\//.test(file.mimetype ?? '')) throw new BadRequestException('image_only');
    const safe = String(file.filename ?? 'avatar').replace(/[^a-zA-Z0-9._-]/g, '_');
    const key = `avatars/${req.user.sub}/${Date.now()}-${safe}`;
    const url = await this.storage.putObject(key, buf, file.mimetype);
    const { rows } = await this.db.query(`UPDATE users SET profile_photo_url=$2, updated_at=now() WHERE id=$1 RETURNING id, profile_photo_url`, [req.user.sub, url]);
    return rows[0];
  }

  // Password change for email users (OTP covers phone users). Current password
  // required when one is set; otherwise the session itself authorizes the set.
  @Post('password')
  async changePassword(@Req() req: any, @Body() b: { current_password?: string; new_password: string }) {
    if (!b.new_password || b.new_password.length < 8) throw new BadRequestException('password_min_8');
    const u = (await this.db.query(`SELECT password_hash FROM users WHERE id=$1`, [req.user.sub])).rows[0];
    if (u?.password_hash) {
      const bcrypt = require('bcryptjs');
      if (!b.current_password || !(await bcrypt.compare(b.current_password, u.password_hash))) throw new BadRequestException('bad_current_password');
    }
    const bcrypt = require('bcryptjs');
    await this.db.query(`UPDATE users SET password_hash=$2 WHERE id=$1`, [req.user.sub, await bcrypt.hash(b.new_password, 10)]);
    return { ok: true };
  }

  // Optional withdrawal PIN (§8.7 PIN/biometric confirmation): 6-digit, bcrypt-hashed.
  // Once set, every withdrawal must present it. Biometric gate lives client-side.
  @Post('withdrawal-pin')
  async setPin(@Req() req: any, @Body() b: { pin: string }) {
    if (!/^[0-9]{6}$/.test(b.pin ?? '')) throw new BadRequestException('pin_6_digits');
    const bcrypt = require('bcryptjs');
    const hash = await bcrypt.hash(b.pin, 10);
    await this.db.query(`UPDATE users SET withdrawal_pin_hash=$2 WHERE id=$1`, [req.user.sub, hash]);
    return { ok: true };
  }

  @Patch('preferences')
  async preferences(@Req() req: any, @Body() b: { display_currency?: string; display_language?: string }) {
    if (b.display_currency !== undefined && !/^[A-Z]{3}$/.test(b.display_currency)) throw new BadRequestException('bad_currency');
    if (b.display_language !== undefined && !/^[a-z]{2}$/.test(b.display_language)) throw new BadRequestException('bad_language');
    const { rows } = await this.db.query(
      `UPDATE users SET display_currency=COALESCE($2, display_currency), display_language=COALESCE($3, display_language), updated_at=now() WHERE id=$1 RETURNING id, display_currency, display_language`,
      [req.user.sub, b.display_currency ?? null, b.display_language ?? null]);
    return rows[0];
  }
}

@Controller('admin/deletion-requests')
@UseGuards(JwtGuard)
export class DeletionAdminController {
  constructor(@Inject(PG_POOL) private db: Pool) {}

  @Get()
  async list(@Req() req: any) {
    return (await this.db.query(`SELECT d.*, u.full_name, u.phone_number FROM deletion_requests d JOIN users u ON u.id=d.user_id WHERE d.status='open' ORDER BY d.requested_at`)).rows;
  }

  @Post(':id/handle')
  async handle(@Req() req: any, @Param('id') id: string, @Body() b: { purge_ids?: boolean }) {
    // Purge ID-document references immediately; account row is suspended pending
    // final compliance-window delete (legal retention, §15.4).
    if (b.purge_ids !== false) {
      await this.db.query(
        `UPDATE users SET identity_reference=NULL, profile_photo_url=NULL WHERE id=(SELECT user_id FROM deletion_requests WHERE id=$1)`, [id]);
    }
    const { rows } = await this.db.query(`UPDATE deletion_requests SET status='handled', handled_at=now() WHERE id=$1 RETURNING *`, [id]);
    await this.db.query(`INSERT INTO admin_audit_log (admin_user_id, action, target_table, target_id, metadata) VALUES ($1,'ndpa.deletion_handle','deletion_requests',$2,$3)`, [req.user.sub, id, JSON.stringify(b)]);
    return rows[0];
  }
}
