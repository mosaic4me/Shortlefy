import { Body, Controller, Inject, Post, Req, BadRequestException, UnauthorizedException } from '@nestjs/common';
import { IsEmail, IsOptional, IsString, MinLength } from 'class-validator';
import * as bcrypt from 'bcryptjs';
import { JwtService } from '@nestjs/jwt';
import { Pool } from 'pg';
import { PG_POOL } from '../database/database.module';
import { SmsService, hashOtp, randomOtp } from './sms.service';
import { normPhone } from '../common/phone';

class SignupDto {
  @IsString() phone_number!: string;
  @IsOptional() @IsEmail() email?: string;
  @IsOptional() @IsString() @MinLength(8) password?: string;
  @IsString() full_name!: string;
  // NDPA §15.4: explicit consent for ID-document storage captured at signup.
  @IsOptional() ndpa_consent?: boolean;
}

class VerifyOtpDto {
  @IsString() phone_number!: string;
  @IsString() code!: string;
}

class LoginDto {
  @IsOptional() @IsString() phone_number?: string;
  @IsOptional() @IsEmail() email?: string;
  @IsOptional() @IsString() password?: string;
}

@Controller('auth')
export class AuthController {
  constructor(@Inject(PG_POOL) private db: Pool, private jwt: JwtService, private sms: SmsService) {}

  @Post('signup')
  async signup(@Body() dto: SignupDto) {
    const phone = normPhone(dto.phone_number);
    const password_hash = dto.password ? await bcrypt.hash(dto.password, 10) : null;
    const { rows } = await this.db.query(
      `INSERT INTO users (phone_number, email, password_hash, full_name, ndpa_consent_at)
       VALUES ($1, NULLIF($2,''), $3, $4, CASE WHEN $5 THEN now() ELSE NULL END)
       ON CONFLICT (phone_number) DO NOTHING RETURNING id, phone_number, full_name`,
      [phone, dto.email ?? null, password_hash, dto.full_name, !!dto.ndpa_consent],
    );
    const user = rows[0] ?? (await this.db.query(`SELECT id, phone_number, full_name FROM users WHERE phone_number=$1`, [phone])).rows[0];
    return { user, next: 'verify_otp' };
  }

  @Post('otp/request')
  async requestOtp(@Body() body: { phone_number: string }) {
    const phone = normPhone(body.phone_number);
    const code = randomOtp();
    const ttl = parseInt(process.env.OTP_TTL_SECONDS ?? '300', 10);
    await this.db.query(`INSERT INTO otp_challenges (phone_number, code_hash, purpose, expires_at) VALUES ($1,$2,'login', now() + ($3 || ' seconds')::interval)`, [
      phone, hashOtp(code), String(ttl),
    ]);
    const r = await this.sms.sendOtp(phone, code);
    return { sent: r.sent, stub: r.stub, ttl_seconds: ttl };
  }

  @Post('otp/verify')
  async verifyOtp(@Body() dto: VerifyOtpDto) {
    const phone = normPhone(dto.phone_number);
    const { rows } = await this.db.query(
      `SELECT * FROM otp_challenges WHERE phone_number=$1 AND purpose='login' AND consumed_at IS NULL AND expires_at > now() ORDER BY created_at DESC LIMIT 1`,
      [phone],
    );
    const ch = rows[0];
    // Abuse throttle: 5 bad attempts locks the challenge (fresh request needed).
    if (ch && ch.attempt_count >= 5) throw new UnauthorizedException('otp_locked');
    if (!ch || ch.code_hash !== hashOtp(dto.code)) {
      if (ch) await this.db.query(`UPDATE otp_challenges SET attempt_count = attempt_count + 1 WHERE id=$1`, [ch.id]);
      throw new UnauthorizedException('invalid_otp');
    }
    await this.db.query(`UPDATE otp_challenges SET consumed_at=now() WHERE id=$1`, [ch.id]);
    const user = (await this.db.query(`SELECT id, phone_number, full_name FROM users WHERE phone_number=$1`, [phone])).rows[0];
    if (!user) throw new UnauthorizedException('no_account');
    const token = await this.jwt.signAsync({ sub: user.id });
    return { access_token: token, user };
  }

  @Post('login')
  async login(@Body() dto: LoginDto) {    const user = (
      await this.db.query(`SELECT * FROM users WHERE phone_number = COALESCE($1, phone_number) AND ($1 IS NOT NULL OR email=$2) LIMIT 1`, [
        dto.phone_number ? normPhone(dto.phone_number) : null, dto.email ?? null,
      ])
    ).rows[0];
    if (!user || user.is_suspended) throw new UnauthorizedException('invalid_credentials');
    if (dto.password && user.password_hash) {
      const ok = await bcrypt.compare(dto.password, user.password_hash);
      if (!ok) throw new UnauthorizedException('invalid_credentials');
    } else if (dto.password) throw new UnauthorizedException('use_otp');
    const token = await this.jwt.signAsync({ sub: user.id });
    return { access_token: token, user: { id: user.id, phone_number: user.phone_number, full_name: user.full_name } };
  }

  // Password reset over the same phone-OTP channel (no email dependency in v1).
  // Separate `purpose` so reset codes never cross-talk with login challenges.
  @Post('password-reset/request')
  async resetRequest(@Body() body: { phone_number: string }) {
    const phone = normPhone(body.phone_number);
    const user = (await this.db.query(`SELECT id FROM users WHERE phone_number=$1`, [phone])).rows[0];
    if (!user) throw new UnauthorizedException('no_account');
    const code = randomOtp();
    const ttl = parseInt(process.env.OTP_TTL_SECONDS ?? '300', 10);
    await this.db.query(`INSERT INTO otp_challenges (phone_number, code_hash, purpose, expires_at) VALUES ($1,$2,'reset', now() + ($3 || ' seconds')::interval)`, [
      phone, hashOtp(code), String(ttl),
    ]);
    const r = await this.sms.sendOtp(phone, code);
    return { sent: r.sent, stub: r.stub, ttl_seconds: ttl };
  }

  @Post('password-reset/confirm')
  async resetConfirm(@Body() body: { phone_number: string; code: string; new_password: string }) {
    const phone = normPhone(body.phone_number);
    if (!body.new_password || body.new_password.length < 8) throw new BadRequestException('password_min_8');
    const { rows } = await this.db.query(
      `SELECT * FROM otp_challenges WHERE phone_number=$1 AND purpose='reset' AND consumed_at IS NULL AND expires_at > now() ORDER BY created_at DESC LIMIT 1`,
      [phone],
    );
    const ch = rows[0];
    if (ch && ch.attempt_count >= 5) throw new UnauthorizedException('otp_locked');
    if (!ch || ch.code_hash !== hashOtp(body.code)) {
      if (ch) await this.db.query(`UPDATE otp_challenges SET attempt_count = attempt_count + 1 WHERE id=$1`, [ch.id]);
      throw new UnauthorizedException('invalid_otp');
    }
    await this.db.query(`UPDATE otp_challenges SET consumed_at=now() WHERE id=$1`, [ch.id]);
    const hash = await bcrypt.hash(body.new_password, 10);
    await this.db.query(`UPDATE users SET password_hash=$2, updated_at=now() WHERE phone_number=$1`, [phone, hash]);
    return { ok: true };
  }

  // Google social sign-in (§7.1). Requires GOOGLE_CLIENT_ID (live gate — without it,
  // 400 provider_not_configured). ID token verified server-side against Google's
  // tokeninfo; aud must match our client. New users are created linked by email
  // with a GOOGLE_<sub> phone placeholder (phone OTP can attach a real number later).
  // Apple sign-in stays pending (needs Apple Services ID + key).
  @Post('google')
  async google(@Body() body: { id_token: string }) {
    const clientId = process.env.GOOGLE_CLIENT_ID ?? '';
    if (!clientId) throw new BadRequestException('provider_not_configured');
    if (!body.id_token) throw new BadRequestException('id_token_required');
    const res = await fetch(`https://oauth2.googleapis.com/tokeninfo?id_token=${body.id_token}`);
    if (!res.ok) throw new UnauthorizedException('bad_google_token');
    const info: any = await res.json();
    if (info.aud !== clientId) throw new UnauthorizedException('bad_audience');
    const email = String(info.email ?? '');
    if (!email) throw new BadRequestException('email_required');
    let user = (await this.db.query(`SELECT id, phone_number, full_name FROM users WHERE email=$1`, [email])).rows[0];
    if (!user) {
      user = (await this.db.query(
        `INSERT INTO users (phone_number, email, full_name) VALUES ($1,$2,$3) RETURNING id, phone_number, full_name`,
        [`GOOGLE_${info.sub}`, email, info.name ?? 'Guest'],
      )).rows[0];
    }
    const token = await this.jwt.signAsync({ sub: user.id });
    return { access_token: token, user };
  }

  // Apple social sign-in (§7.1). Requires APPLE_CLIENT_ID (Services ID, live gate).
  // The identityToken JWT is verified server-side against Apple's JWKS (RS256,
  // iss appleid.apple.com, aud = our Services ID, exp fresh) — no Apple secret
  // needed for verification. Hidden-relay emails without an address are rejected.
  @Post('apple')
  async apple(@Body() body: { identity_token: string }) {
    const clientId = process.env.APPLE_CLIENT_ID ?? '';
    if (!clientId) throw new BadRequestException('provider_not_configured');
    if (!body.identity_token) throw new BadRequestException('id_token_required');
    const crypto = require('crypto');
    const b64u = (s: string) => Buffer.from(s.replace(/-/g, '+').replace(/_/g, '/'), 'base64').toString('utf8');
    const [hB64, pB64, sigB64] = body.identity_token.split('.');
    if (!hB64 || !pB64 || !sigB64) throw new UnauthorizedException('bad_apple_token');
    const header = JSON.parse(b64u(hB64));
    const payload = JSON.parse(b64u(pB64));
    const jwks: any = await (await fetch('https://appleid.apple.com/auth/keys')).json();
    const jwk = (jwks.keys ?? []).find((k: any) => k.kid === header.kid && k.kty === 'RSA');
    if (!jwk) throw new UnauthorizedException('bad_apple_key');
    const key = crypto.createPublicKey({ key: jwk, format: 'jwk' });
    const sig = Buffer.from(sigB64.replace(/-/g, '+').replace(/_/g, '/'), 'base64');
    if (!crypto.verify('sha256', Buffer.from(`${hB64}.${pB64}`), key, sig)) throw new UnauthorizedException('bad_apple_sig');
    if (payload.iss !== 'https://appleid.apple.com' || payload.aud !== clientId) throw new UnauthorizedException('bad_audience');
    if (payload.exp * 1000 < Date.now()) throw new UnauthorizedException('expired_apple_token');
    const email = String(payload.email ?? '');
    if (!email) throw new BadRequestException('email_required');
    let user = (await this.db.query(`SELECT id, phone_number, full_name FROM users WHERE email=$1`, [email])).rows[0];
    if (!user) {
      user = (await this.db.query(
        `INSERT INTO users (phone_number, email, full_name) VALUES ($1,$2,$3) RETURNING id, phone_number, full_name`,
        [`APPLE_${payload.sub}`, email, 'Guest'],
      )).rows[0];
    }
    const token = await this.jwt.signAsync({ sub: user.id });
    return { access_token: token, user };
  }

  @Post('role')
  async myRoles(@Req() req: any) {    const userId = (req as any).user?.sub ?? (req as any).user?.id;
    if (!userId) throw new UnauthorizedException('no_session');
    const owner = (await this.db.query(`SELECT * FROM owner_profiles WHERE user_id=$1`, [userId])).rows[0] ?? null;
    return { guest: true, owner, can_switch: !!owner && owner.onboarding_status === 'approved' };
  }
}
