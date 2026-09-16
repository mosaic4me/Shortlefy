import { Body, Controller, Inject, Post, Req, UnauthorizedException } from '@nestjs/common';
import { IsEmail, IsOptional, IsString, MinLength } from 'class-validator';
import * as bcrypt from 'bcryptjs';
import { JwtService } from '@nestjs/jwt';
import { Pool } from 'pg';
import { PG_POOL } from '../database/database.module';
import { SmsService, hashOtp, randomOtp } from './sms.service';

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
    const password_hash = dto.password ? await bcrypt.hash(dto.password, 10) : null;
    const { rows } = await this.db.query(
      `INSERT INTO users (phone_number, email, password_hash, full_name, ndpa_consent_at)
       VALUES ($1, NULLIF($2,''), $3, $4, CASE WHEN $5 THEN now() ELSE NULL END)
       ON CONFLICT (phone_number) DO NOTHING RETURNING id, phone_number, full_name`,
      [dto.phone_number, dto.email ?? null, password_hash, dto.full_name, !!dto.ndpa_consent],
    );
    const user = rows[0] ?? (await this.db.query(`SELECT id, phone_number, full_name FROM users WHERE phone_number=$1`, [dto.phone_number])).rows[0];
    return { user, next: 'verify_otp' };
  }

  @Post('otp/request')
  async requestOtp(@Body() body: { phone_number: string }) {
    const code = randomOtp();
    const ttl = parseInt(process.env.OTP_TTL_SECONDS ?? '300', 10);
    await this.db.query(`INSERT INTO otp_challenges (phone_number, code_hash, expires_at) VALUES ($1,$2, now() + ($3 || ' seconds')::interval)`, [
      body.phone_number, hashOtp(code), String(ttl),
    ]);
    const r = await this.sms.sendOtp(body.phone_number, code);
    return { sent: r.sent, stub: r.stub, ttl_seconds: ttl };
  }

  @Post('otp/verify')
  async verifyOtp(@Body() dto: VerifyOtpDto) {
    const { rows } = await this.db.query(
      `SELECT * FROM otp_challenges WHERE phone_number=$1 AND consumed_at IS NULL AND expires_at > now() ORDER BY created_at DESC LIMIT 1`,
      [dto.phone_number],
    );
    const ch = rows[0];
    if (!ch || ch.code_hash !== hashOtp(dto.code)) throw new UnauthorizedException('invalid_otp');
    await this.db.query(`UPDATE otp_challenges SET consumed_at=now() WHERE id=$1`, [ch.id]);
    const user = (await this.db.query(`SELECT id, phone_number, full_name FROM users WHERE phone_number=$1`, [dto.phone_number])).rows[0];
    if (!user) throw new UnauthorizedException('no_account');
    const token = await this.jwt.signAsync({ sub: user.id });
    return { access_token: token, user };
  }

  @Post('login')
  async login(@Body() dto: LoginDto) {
    const user = (
      await this.db.query(`SELECT * FROM users WHERE phone_number = COALESCE($1, phone_number) AND ($1 IS NOT NULL OR email=$2) LIMIT 1`, [
        dto.phone_number ?? null, dto.email ?? null,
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

  @Post('role')
  async myRoles(@Req() req: any) {
    const userId = (req as any).user?.sub ?? (req as any).user?.id;
    if (!userId) throw new UnauthorizedException('no_session');
    const owner = (await this.db.query(`SELECT * FROM owner_profiles WHERE user_id=$1`, [userId])).rows[0] ?? null;
    return { guest: true, owner, can_switch: !!owner && owner.onboarding_status === 'approved' };
  }
}
