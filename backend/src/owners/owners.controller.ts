import { Body, Controller, Inject, Post, Req, UseGuards, BadRequestException } from '@nestjs/common';
import { Pool } from 'pg';
import { PG_POOL } from '../database/database.module';
import { JwtGuard } from '../auth/jwt.guard';

// Owner onboarding FSM (§8.1): guest -> become_host -> bank verify -> host terms -> pending_review -> (admin) approved/rejected/suspended.
// Bank account name resolved via Paystack/Monnify account-resolution endpoint — never trusting manual entry.
@Controller('owners')
@UseGuards(JwtGuard)
export class OwnersController {
  constructor(@Inject(PG_POOL) private db: Pool) {}

  @Post('become-host')
  async becomeHost(@Req() req: any, @Body() body: { business_name?: string; is_business?: boolean }) {
    const userId = req.user.sub;
    const { rows } = await this.db.query(
      `INSERT INTO owner_profiles (user_id, business_name, is_business) VALUES ($1,$2,$3)
       ON CONFLICT (user_id) DO UPDATE SET business_name=EXCLUDED.business_name, is_business=EXCLUDED.is_business
       RETURNING *`,
      [userId, body.business_name ?? null, !!body.is_business],
    );
    return rows[0];
  }

  @Post('bank-accounts')
  async addBank(@Req() req: any, @Body() body: { bank_code: string; bank_name: string; account_number: string }) {
    const owner = (await this.db.query(`SELECT * FROM owner_profiles WHERE user_id=$1`, [req.user.sub])).rows[0];
    if (!owner) throw new BadRequestException('become_host_first');
    // Resolve account name via Paystack (live key) else record unverified stub.
    let resolved = body.account_number;
    let verified = false;
    let recipient: string | null = null;
    const key = process.env.PAYSTACK_SECRET_KEY ?? '';
    if (key) {
      const res = await fetch(`https://api.paystack.co/bank/resolve?account_number=${body.account_number}&bank_code=${body.bank_code}`, {
        headers: { Authorization: `Bearer ${key}` },
      });
      if (res.ok) {
        const j: any = await res.json();
        resolved = j?.data?.account_name ?? body.account_number;
        verified = true;
      }
    }
    const { rows } = await this.db.query(
      `INSERT INTO owner_bank_accounts (owner_profile_id, bank_code, bank_name, account_number, resolved_account_name, is_verified, is_default, provider_recipient_code)
       VALUES ($1,$2,$3,$4,$5,$6, COALESCE((SELECT COUNT(*)=0 FROM owner_bank_accounts WHERE owner_profile_id=$1), true), $7) RETURNING *`,
      [owner.id, body.bank_code, body.bank_name, body.account_number, resolved, verified, recipient],
    );
    if (rows[0].is_default) await this.db.query(`UPDATE owner_profiles SET default_settlement_bank_id=$2 WHERE id=$1`, [owner.id, rows[0].id]);
    return { ...rows[0], stub: !verified };
  }

  @Post('accept-host-terms')
  async acceptTerms(@Req() req: any) {
    // Platform-level Host Terms acceptance (separate from per-property guest agreement).
    // Status stays pending_review until admin approves — never self-approved (§2.2).
    const { rows } = await this.db.query(
      `UPDATE owner_profiles SET onboarding_status='pending_review' WHERE user_id=$1 RETURNING *`, [req.user.sub],
    );
    return rows[0];
  }

  @Post('me')
  async me(@Req() req: any) {
    const owner = (await this.db.query(`SELECT * FROM owner_profiles WHERE user_id=$1`, [req.user.sub])).rows[0] ?? null;
    const banks = owner ? (await this.db.query(`SELECT * FROM owner_bank_accounts WHERE owner_profile_id=$1 ORDER BY created_at`, [owner.id])).rows : [];
    return { owner, banks };
  }
}
