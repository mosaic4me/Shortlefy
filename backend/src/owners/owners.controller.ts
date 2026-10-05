import { Body, Controller, Inject, Post, Req, UseGuards, BadRequestException, ForbiddenException } from '@nestjs/common';
import { Pool } from 'pg';
import { PG_POOL } from '../database/database.module';
import { JwtGuard } from '../auth/jwt.guard';
import { normPhone } from '../common/phone';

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

  // Switch the default payout destination (verified accounts only).
  @Post('bank-accounts/default')
  async setDefaultBank(@Req() req: any, @Body() body: { bank_account_id: string }) {
    const owner = (await this.db.query(`SELECT * FROM owner_profiles WHERE user_id=$1`, [req.user.sub])).rows[0];
    if (!owner) throw new BadRequestException('become_host_first');
    const bank = (await this.db.query(`SELECT * FROM owner_bank_accounts WHERE id=$1 AND owner_profile_id=$2`, [body.bank_account_id, owner.id])).rows[0];
    if (!bank) throw new BadRequestException('bank_not_found');
    if (!bank.is_verified) throw new BadRequestException('bank_not_verified');
    await this.db.query(`UPDATE owner_bank_accounts SET is_default=false WHERE owner_profile_id=$1`, [owner.id]);
    await this.db.query(`UPDATE owner_bank_accounts SET is_default=true WHERE id=$1`, [bank.id]);
    await this.db.query(`UPDATE owner_profiles SET default_settlement_bank_id=$2 WHERE id=$1`, [owner.id, bank.id]);
    return { ok: true, default_bank_id: bank.id };
  }

  // Remove a payout destination. Default cannot be removed while other banks
  // exist (switch default first); last bank cannot be removed either.
  @Post('bank-accounts/remove')
  async removeBank(@Req() req: any, @Body() body: { bank_account_id: string }) {
    const owner = (await this.db.query(`SELECT * FROM owner_profiles WHERE user_id=$1`, [req.user.sub])).rows[0];
    if (!owner) throw new BadRequestException('become_host_first');
    const bank = (await this.db.query(`SELECT * FROM owner_bank_accounts WHERE id=$1 AND owner_profile_id=$2`, [body.bank_account_id, owner.id])).rows[0];
    if (!bank) throw new BadRequestException('bank_not_found');
    const count = +(await this.db.query(`SELECT COUNT(*) AS n FROM owner_bank_accounts WHERE owner_profile_id=$1`, [owner.id])).rows[0].n;
    if (count <= 1) throw new BadRequestException('last_bank_kept');
    if (bank.is_default) throw new BadRequestException('default_bank_kept');
    await this.db.query(`DELETE FROM owner_bank_accounts WHERE id=$1`, [bank.id]);
    return { ok: true };
  }

  @Post('accept-host-terms')
  async acceptTerms(@Req() req: any) {
    // Platform-level Host Terms acceptance (separate from per-property guest agreement).
    // Never demotes an approved owner back to review on re-accept.
    const { rows } = await this.db.query(
      `UPDATE owner_profiles SET onboarding_status=CASE WHEN onboarding_status='approved' THEN 'approved' ELSE 'pending_review' END WHERE user_id=$1 RETURNING *`, [req.user.sub],
    );
    return rows[0];
  }

  @Post('me')
  async me(@Req() req: any) {    const owner = (await this.db.query(`SELECT * FROM owner_profiles WHERE user_id=$1`, [req.user.sub])).rows[0] ?? null;
    const banks = owner ? (await this.db.query(`SELECT * FROM owner_bank_accounts WHERE owner_profile_id=$1 ORDER BY created_at`, [owner.id])).rows : [];
    return { owner, banks };
  }

  // Verification notes addressed to me (§10.1 request-info): my owner profile +
  // all my properties, newest first. Owners act on these, then await re-review.
  @Post('notes')
  async myNotes(@Req() req: any) {
    const owner = (await this.db.query(`SELECT * FROM owner_profiles WHERE user_id=$1`, [req.user.sub])).rows[0];
    if (!owner) throw new BadRequestException('not_an_owner');
    const props = (await this.db.query(`SELECT id FROM properties WHERE owner_profile_id=$1`, [owner.id])).rows;
    const ids = props.map((p: any) => p.id);
    const { rows } = await this.db.query(
      `SELECT * FROM verification_notes WHERE (target_type='owner' AND target_id=$1) OR (target_type='property' AND target_id = ANY($2::uuid[])) ORDER BY created_at DESC`,
      [owner.id, ids]);
    return rows;
  }

  // Property list with status chips (§8.4): active/under review/paused/rejected +
  // cover photo + 30-day booking counts per property.
  @Post('properties')
  async myProperties(@Req() req: any) {
    const owner = (await this.db.query(`SELECT * FROM owner_profiles WHERE user_id=$1`, [req.user.sub])).rows[0];
    if (!owner) throw new BadRequestException('not_an_owner');
    const props = (await this.db.query(
      `SELECT p.*, l.city, l.neighborhood,
        (SELECT url FROM property_media m WHERE m.property_id=p.id ORDER BY display_order LIMIT 1) AS photo,
        (SELECT COUNT(*) FROM bookings b WHERE b.property_id=p.id AND b.created_at > now() - interval '30 days') AS bookings_30d
       FROM properties p JOIN locations l ON l.id=p.location_id WHERE p.owner_profile_id=$1 ORDER BY p.updated_at DESC`, [owner.id])).rows;
    return props;
  }

  // Team access (v1.5 roadmap, endpoints day-one): invite by phone, scoped
  // calendar_only/full, list, remove. Owner-only; UI follows.
  @Post('team/invite')
  async invite(@Req() req: any, @Body() b: { property_id: string; phone_number: string; permission_scope?: 'calendar_only' | 'full' }) {
    const owner = (await this.db.query(`SELECT * FROM owner_profiles WHERE user_id=$1`, [req.user.sub])).rows[0];
    if (!owner) throw new BadRequestException('not_an_owner');
    const prop = (await this.db.query(`SELECT id FROM properties WHERE id=$1 AND owner_profile_id=$2`, [b.property_id, owner.id])).rows[0];
    if (!prop) throw new ForbiddenException('not_your_property');
    const user = (await this.db.query(`SELECT id FROM users WHERE phone_number=$1`, [normPhone(b.phone_number)])).rows[0];
    if (!user) throw new BadRequestException('user_not_found');
    const scope = b.permission_scope === 'full' ? 'full' : 'calendar_only';
    const { rows } = await this.db.query(
      `INSERT INTO property_managers (property_id, user_id, permission_scope) VALUES ($1,$2,$3)
       ON CONFLICT (property_id, user_id) DO UPDATE SET permission_scope=EXCLUDED.permission_scope RETURNING *`,
      [b.property_id, user.id, scope]);
    return rows[0];
  }

  @Post('team/list')
  async teamList(@Req() req: any, @Body() b: { property_id: string }) {
    const owner = (await this.db.query(`SELECT * FROM owner_profiles WHERE user_id=$1`, [req.user.sub])).rows[0];
    if (!owner) throw new BadRequestException('not_an_owner');
    return (await this.db.query(
      `SELECT pm.*, u.full_name, u.phone_number FROM property_managers pm JOIN users u ON u.id=pm.user_id
       WHERE pm.property_id=$1 AND EXISTS (SELECT 1 FROM properties p WHERE p.id=$1 AND p.owner_profile_id=$2)`,
      [b.property_id, owner.id])).rows;
  }

  @Post('team/remove')
  async teamRemove(@Req() req: any, @Body() b: { property_id: string; user_id: string }) {
    const owner = (await this.db.query(`SELECT * FROM owner_profiles WHERE user_id=$1`, [req.user.sub])).rows[0];
    if (!owner) throw new BadRequestException('not_an_owner');
    await this.db.query(
      `DELETE FROM property_managers WHERE property_id=$1 AND user_id=$2
       AND EXISTS (SELECT 1 FROM properties p WHERE p.id=$1 AND p.owner_profile_id=$3)`,
      [b.property_id, b.user_id, owner.id]);
    return { ok: true };
  }

  // Featured placement request (§13 v1.5+): owner asks, admin approves into a
  // curated collection. Provider charging for featuring lands with live keys.
  @Post('featured-request')
  async featuredRequest(@Req() req: any, @Body() b: { property_id: string }) {
    const owner = (await this.db.query(`SELECT * FROM owner_profiles WHERE user_id=$1`, [req.user.sub])).rows[0];
    if (!owner) throw new BadRequestException('not_an_owner');
    const prop = (await this.db.query(`SELECT id FROM properties WHERE id=$1 AND owner_profile_id=$2 AND status='active'`, [b.property_id, owner.id])).rows[0];
    if (!prop) throw new BadRequestException('property_not_active');
    const { rows } = await this.db.query(
      `INSERT INTO featured_requests (property_id, owner_profile_id) VALUES ($1,$2) RETURNING *`, [b.property_id, owner.id]);
    return rows[0];
  }

  // Owner analytics/ops suite (§8.5): per-property + portfolio revenue, occupancy
  // (rolling 30-day), market-median price for same neighborhood/bedroom bracket
  // from Shortlefy's own anonymized booking data (plain SQL heuristics, no ML),
  // low-occupancy flags, per-property reservation-window override read.
  @Post('analytics')
  async analytics(@Req() req: any, @Body() b: { occupancy_threshold?: number }) {
    const owner = (await this.db.query(`SELECT * FROM owner_profiles WHERE user_id=$1`, [req.user.sub])).rows[0];
    if (!owner) throw new BadRequestException('not_an_owner');
    const threshold = b.occupancy_threshold ?? 0.4;
    const props = (await this.db.query(`SELECT p.*, l.neighborhood FROM properties p JOIN locations l ON l.id=p.location_id WHERE p.owner_profile_id=$1`, [owner.id])).rows;
    const out: any[] = [];
    for (const p of props) {
      const rev = (await this.db.query(
        `SELECT COALESCE(SUM(owner_payout_kobo),0)::bigint s, COUNT(*) c FROM bookings
         WHERE property_id=$1 AND status IN ('confirmed','checked_in','completed') AND created_at > now() - interval '30 days'`, [p.id])).rows[0];
      const nights = (await this.db.query(
        `SELECT COALESCE(SUM(check_out_date - check_in_date),0)::int n FROM bookings
         WHERE property_id=$1 AND status IN ('confirmed','checked_in','completed') AND check_in_date > CURRENT_DATE - 30`, [p.id])).rows[0];
      const occupancy = Number(nights.n) / 30;
      const median = (await this.db.query(
        `SELECT percentile_cont(0.5) WITHIN GROUP (ORDER BY p2.base_nightly_rate_kobo)::bigint m FROM properties p2
         JOIN locations l2 ON l2.id=p2.location_id
         WHERE p2.status='active' AND l2.neighborhood=$1 AND p2.bedroom_count=$2`, [p.neighborhood, p.bedroom_count])).rows[0];
      out.push({ property_id: p.id, title: p.title, revenue_30d_kobo: Number(rev.s), bookings_30d: +rev.c, occupancy_30d: occupancy, market_median_kobo: median.m ? Number(median.m) : null, low_occupancy: occupancy < threshold, reservation_hold_minutes: p.reservation_hold_minutes });
    }
    return out;
  }
}
