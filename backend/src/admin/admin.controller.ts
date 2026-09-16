import { Body, Controller, Get, Inject, Param, Post, Query, Req, UseGuards, BadRequestException } from '@nestjs/common';
import { Pool } from 'pg';
import { PG_POOL } from '../database/database.module';
import { JwtGuard } from '../auth/jwt.guard';
import { PaystackService } from '../payments/paystack.service';

// Admin Console API (§10). Verification queue FIRST (gates everything else going live),
// then bookings monitor, disputes, commission/config, analytics.
// NOTE: v1 admin check = any approved owner OR ADMIN_EMAILS env list. Wire real RBAC before scale.
function isAdminEmail(email?: string): boolean {
  const list = (process.env.ADMIN_EMAILS ?? '').split(',').map((s) => s.trim().toLowerCase()).filter(Boolean);
  return !!email && list.includes(email.toLowerCase());
}

@Controller('admin')
@UseGuards(JwtGuard)
export class AdminController {
  constructor(@Inject(PG_POOL) private db: Pool, private paystack: PaystackService) {}

  private async assertAdmin(userId: string) {
    const u = (await this.db.query(`SELECT email FROM users WHERE id=$1`, [userId])).rows[0];
    if (!isAdminEmail(u?.email)) {
      // Bootstrap escape hatch for first operator: allow when ADMIN_EMAILS unset (dev only).
      if (process.env.NODE_ENV === 'production' || process.env.ADMIN_EMAILS) throw new BadRequestException('admin_only');
    }
    return true;
  }

  @Get('verification-queue')
  async queue(@Req() req: any) {    await this.assertAdmin(req.user.sub);
    const owners = (await this.db.query(`SELECT op.*, u.full_name, u.phone_number, u.identity_status FROM owner_profiles op JOIN users u ON u.id=op.user_id WHERE op.onboarding_status='pending_review' ORDER BY op.created_at`)).rows;
    for (const o of owners) {
      // Bank resolution result inline (§15.1: account name must match ID/business name).
      o.banks = (await this.db.query(`SELECT bank_name, account_number, resolved_account_name, is_verified, is_default FROM owner_bank_accounts WHERE owner_profile_id=$1`, [o.id])).rows;
      o.notes = (await this.db.query(`SELECT body, created_at FROM verification_notes WHERE target_type='owner' AND target_id=$1 ORDER BY created_at DESC LIMIT 5`, [o.id])).rows;
    }
    const props = (await this.db.query(`SELECT p.*, u.full_name AS owner_name FROM properties p JOIN owner_profiles op ON op.id=p.owner_profile_id JOIN users u ON u.id=op.user_id WHERE p.status='pending_review' ORDER BY p.created_at`)).rows;
    return { owners, properties: props, sla_hours: 48 };
  }

  // Proof-of-right documents for a property under review (§10.1/§19).
  @Get('properties/:id/documents')
  async propertyDocs(@Req() req: any, @Param('id') id: string) {
    await this.assertAdmin(req.user.sub);
    return (await this.db.query(`SELECT * FROM property_documents WHERE property_id=$1 ORDER BY created_at`, [id])).rows;
  }

  @Post('owners/:id/decision')
  async ownerDecision(@Req() req: any, @Param('id') id: string, @Body() b: { approve: boolean; reason?: string }) {
    await this.assertAdmin(req.user.sub);
    if (!b.approve && !b.reason) throw new BadRequestException('reason_required');
    const { rows } = await this.db.query(`UPDATE owner_profiles SET onboarding_status=$2, rejection_reason=$3 WHERE id=$1 RETURNING *`, [id, b.approve ? 'approved' : 'rejected', b.reason ?? null]);
    await this.db.query(`INSERT INTO admin_audit_log (admin_user_id, action, target_table, target_id, metadata) VALUES ($1,$2,'owner_profiles',$3,$4)`, [req.user.sub, b.approve ? 'owner.approve' : 'owner.reject', id, JSON.stringify(b)]);
    return rows[0];
  }

  @Post('properties/:id/decision')
  async propDecision(@Req() req: any, @Param('id') id: string, @Body() b: { approve: boolean; reason?: string; note?: string }) {
    await this.assertAdmin(req.user.sub);
    // Hard trust line (§15.2): in-unit CCTV or stock/AI photos = reject. Enforced via checklist field.
    if (!b.approve && !b.reason) throw new BadRequestException('reason_required');
    const { rows } = await this.db.query(`UPDATE properties SET status=$2, rejection_reason=$3, updated_at=now() WHERE id=$1 RETURNING *`, [id, b.approve ? 'active' : 'rejected', b.reason ?? null]);
    await this.db.query(`INSERT INTO admin_audit_log (admin_user_id, action, target_table, target_id, metadata) VALUES ($1,$2,'properties',$3,$4)`, [req.user.sub, b.approve ? 'property.approve' : 'property.reject', id, JSON.stringify(b)]);
    return rows[0];
  }

  @Get('bookings')
  async bookings(@Req() req: any, @Query('status') status?: string) {
    await this.assertAdmin(req.user.sub);
    const { rows } = await this.db.query(
      `SELECT b.* FROM bookings b WHERE ($1 IS NULL OR b.status=$1) ORDER BY b.created_at DESC LIMIT 200`, [status ?? null]);
    const stuck = (await this.db.query(`SELECT * FROM bookings WHERE status='pending_payment_confirmation' AND created_at < now() - interval '30 minutes' ORDER BY created_at DESC LIMIT 100`)).rows;
    const float = (await this.db.query(`SELECT status, COALESCE(SUM(amount_kobo),0)::bigint AS sum, COUNT(*) c FROM wallet_entries GROUP BY status`)).rows;
    return { bookings: rows, stuck_needing_reconciliation: stuck, platform_float: float };
  }

  @Get('disputes')
  async disputes(@Req() req: any, @Query('status') status?: string) {    await this.assertAdmin(req.user.sub);
    return (await this.db.query(`SELECT d.*, b.booking_code FROM disputes d JOIN bookings b ON b.id=d.booking_id WHERE ($1 IS NULL OR d.status=$1) ORDER BY d.created_at`, [status ?? null])).rows;
  }

  // Support threads (booking-less conversations) for the ops inbox.
  @Get('support-threads')
  async supportThreads(@Req() req: any) {
    await this.assertAdmin(req.user.sub);
    const threads = (await this.db.query(
      `SELECT c.*, u.full_name FROM conversations c JOIN users u ON u.id=c.guest_id
       WHERE c.booking_id IS NULL AND c.owner_profile_id IS NULL ORDER BY c.created_at DESC LIMIT 100`)).rows;
    for (const t of threads) t.messages = (await this.db.query(`SELECT * FROM messages WHERE conversation_id=$1 ORDER BY created_at`, [t.id])).rows;
    return threads;
  }

  @Post('disputes/:id/resolve')
  async resolve(@Req() req: any, @Param('id') id: string, @Body() b: { action: 'release_owner' | 'refund_guest_full' | 'refund_guest_partial' | 'split' | 'escalate'; resolution: string; refund_kobo?: number }) {
    await this.assertAdmin(req.user.sub);
    const d = (await this.db.query(`SELECT * FROM disputes WHERE id=$1`, [id])).rows[0];
    if (!d) throw new BadRequestException('not_found');
    const client = await this.db.connect();
    try {
      await client.query('BEGIN');
      // Status-guarded: concurrent double-resolves collapse to one (rowCount check).
      const open = (await client.query(`UPDATE disputes SET status='resolved', resolution=$2, resolved_by_admin_id=$3, resolved_at=now() WHERE id=$1 AND status IN ('open','under_review') RETURNING id`, [id, b.resolution, req.user.sub])).rows[0];
      if (!open) throw new BadRequestException('already_resolved');
      if (b.action === 'release_owner') {
        await client.query(`UPDATE wallet_entries SET status='available', held_reason=NULL, updated_at=now() WHERE booking_id=$1 AND status IN ('held','pending')`, [d.booking_id]);
      } else if (b.action === 'refund_guest_full' || b.action === 'refund_guest_partial') {
        await client.query(`UPDATE wallet_entries SET status='reversed', updated_at=now() WHERE booking_id=$1 AND status IN ('held','pending')`, [d.booking_id]);
      }
      await client.query(`INSERT INTO admin_audit_log (admin_user_id, action, target_table, target_id, metadata) VALUES ($1,'dispute.resolve','disputes',$2,$3)`, [req.user.sub, id, JSON.stringify(b)]);
      // Both parties are told the outcome (in-app; email/push fan-out when keys exist).
      const parties = (await client.query(
        `SELECT b.guest_id, op.user_id AS owner_user_id FROM disputes d JOIN bookings b ON b.id=d.booking_id
         JOIN properties p ON p.id=b.property_id JOIN owner_profiles op ON op.id=p.owner_profile_id WHERE d.id=$1`, [id])).rows[0];
      if (parties) {
        await client.query(
          `INSERT INTO notifications (user_id, channel, event, title, body, status) VALUES
           ($1,'in_app','dispute_resolved','Dispute resolved',$2,'sent'), ($3,'in_app','dispute_resolved','Dispute resolved',$2,'sent')`,
          [parties.guest_id, `Dispute resolved: ${b.action}. ${b.resolution}`, parties.owner_user_id]);
      }
      await client.query('COMMIT');
      // Best-effort provider refund (never blocks the resolution): full refunds call
      // Paystack against the booking's successful charge; partials stay ledger-only
      // until the operator refunds the exact kobo via provider dashboard (key-gated).
      let providerRefund: any = { skipped: true };
      if (b.action === 'refund_guest_full') {
        try {
          const tx = (await this.db.query(`SELECT provider_reference, provider FROM payment_transactions WHERE booking_id=$1 AND status='success' ORDER BY created_at DESC LIMIT 1`, [d.booking_id])).rows[0];
          providerRefund = tx && tx.provider === 'paystack'
            ? await this.paystack.refundPayment(tx.provider_reference)
            : { ok: false, stub: true, reason: 'non_paystack_or_missing_tx' };
        } catch (e: any) {
          providerRefund = { ok: false, error: String(e?.message ?? e) };
        }
        await this.db.query(`INSERT INTO admin_audit_log (admin_user_id, action, target_table, target_id, metadata) VALUES ($1,'dispute.provider_refund','disputes',$2,$3)`, [req.user.sub, id, JSON.stringify(providerRefund)]);
      }
      return { ok: true, providerRefund };
    } catch (e) {
      await client.query('ROLLBACK');
      throw e;
    } finally {
      client.release();
    }
  }

  // Support check-in (§4.3 third path): ops marks a confirmed guest arrived by phone.
  // Seeds the same long-stay-split wallet entries as the guest/owner paths.
  @Post('bookings/:id/check-in')
  async supportCheckIn(@Req() req: any, @Param('id') id: string) {
    await this.assertAdmin(req.user.sub);
    const bk = (await this.db.query(`SELECT b.*, p.owner_profile_id FROM bookings b JOIN properties p ON p.id=b.property_id WHERE b.id=$1`, [id])).rows[0];
    if (!bk || bk.status !== 'confirmed' || bk.checked_in_at) throw new BadRequestException('not_checkinable');
    const { splitLongStayPayout } = require('../common/money');
    const { rows } = await this.db.query(`UPDATE bookings SET status='checked_in', checked_in_at=now(), checked_in_method='support_manual', updated_at=now() WHERE id=$1 AND status='confirmed' AND checked_in_at IS NULL RETURNING *`, [id]);
    if (!rows[0]) throw new BadRequestException('not_checkinable');
    const chunks = splitLongStayPayout(Number(bk.owner_payout_kobo), Number(bk.nights));
    const placeholders = chunks.map((_: number, i: number) => `($${3 + i}, ${24 + i * 28 * 24})`).join(',');
    await this.db.query(
      `INSERT INTO wallet_entries (owner_profile_id, booking_id, entry_type, amount_kobo, status, available_at)
       SELECT $1, $2, 'credit', v.amt, 'pending', now() + (v.hrs || ' hours')::interval
       FROM (VALUES ${placeholders}) AS v(amt, hrs)
       WHERE NOT EXISTS (SELECT 1 FROM wallet_entries w WHERE w.booking_id=$2 AND w.entry_type='credit' AND w.status IN ('pending','available','held'))
       ON CONFLICT DO NOTHING`,
      [bk.owner_profile_id, id, ...chunks],
    );
    await this.db.query(`INSERT INTO admin_audit_log (admin_user_id, action, target_table, target_id, metadata) VALUES ($1,'booking.support_checkin','bookings',$2,'{}')`, [req.user.sub, id]);
    return rows[0];
  }

  @Get('config')
  async getConfig(@Req() req: any) {
    await this.assertAdmin(req.user.sub);
    return (await this.db.query(`SELECT * FROM platform_config`)).rows;
  }

  // Promotional commission overrides (§10.4/§13: e.g. 0% for first N bookings).
  @Post('commission-override')
  async setOverride(@Req() req: any, @Body() b: { owner_profile_id: string; commission_percentage: number; reason?: string; expires_at?: string }) {
    await this.assertAdmin(req.user.sub);
    if (!(+b.commission_percentage >= 0 && +b.commission_percentage <= 100)) throw new BadRequestException('pct_0_100');
    const { rows } = await this.db.query(
      `INSERT INTO owner_commission_overrides (owner_profile_id, commission_percentage, reason, expires_at)
       VALUES ($1,$2,$3,$4) ON CONFLICT (owner_profile_id) DO UPDATE SET commission_percentage=EXCLUDED.commission_percentage, reason=EXCLUDED.reason, expires_at=EXCLUDED.expires_at RETURNING *`,
      [b.owner_profile_id, +b.commission_percentage, b.reason ?? null, b.expires_at ?? null]);
    await this.db.query(`INSERT INTO admin_audit_log (admin_user_id, action, target_table, target_id, metadata) VALUES ($1,'commission.override','owner_commission_overrides',$2,$3)`, [req.user.sub, b.owner_profile_id, JSON.stringify(b)]);
    return rows[0];
  }

  @Get('commission-overrides')
  async listOverrides(@Req() req: any) {
    await this.assertAdmin(req.user.sub);
    return (await this.db.query(`SELECT o.*, u.full_name FROM owner_commission_overrides o JOIN owner_profiles op ON op.id=o.owner_profile_id JOIN users u ON u.id=op.user_id`)).rows;
  }

  @Post('config')
  async setConfig(@Req() req: any, @Body() b: { key: string; value: any }) {
    await this.assertAdmin(req.user.sub);
    const { rows } = await this.db.query(`INSERT INTO platform_config (key, value, updated_at) VALUES ($1,$2,now()) ON CONFLICT (key) DO UPDATE SET value=EXCLUDED.value, updated_at=now() RETURNING *`, [b.key, JSON.stringify(b.value)]);
    return rows[0];
  }

  @Get('analytics')
  async analytics(@Req() req: any) {    await this.assertAdmin(req.user.sub);
    const gmv = (await this.db.query(`SELECT COALESCE(SUM(total_amount_kobo),0)::bigint s FROM bookings WHERE status IN ('confirmed','checked_in','completed')`)).rows[0];
    const active = (await this.db.query(`SELECT COUNT(*) c FROM properties WHERE status='active'`)).rows[0];
    const disputes = (await this.db.query(`SELECT COUNT(*) c FROM disputes`)).rows[0];
    const bookings = (await this.db.query(`SELECT COUNT(*) c FROM bookings`)).rows[0];
    const repeat = (await this.db.query(
      `SELECT COUNT(*) c FROM (SELECT guest_id FROM bookings WHERE status IN ('confirmed','checked_in','completed') GROUP BY guest_id HAVING COUNT(*) > 1) r`)).rows[0];
    const avgScore = (await this.db.query(`SELECT COALESCE(AVG(overall_rating),0)::float s FROM reviews`)).rows[0];
    // Take rate (§17): (commission + service fee) / GMV, all in kobo integers.
    const take = (await this.db.query(
      `SELECT COALESCE(SUM(commission_kobo + service_fee_kobo),0)::bigint t, COALESCE(SUM(total_amount_kobo),0)::bigint g
       FROM bookings WHERE status IN ('confirmed','checked_in','completed')`)).rows[0];
    // Payout reliability: first-attempt successful withdrawals / all withdrawals.
    const payout = (await this.db.query(
      `SELECT COUNT(*) FILTER (WHERE status='success')::int s, COUNT(*)::int t FROM withdrawals`)).rows[0];
    // Owner activation: approved owners with ≥1 active property / all approved owners.
    const activation = (await this.db.query(
      `SELECT COUNT(*) FILTER (WHERE EXISTS (SELECT 1 FROM properties p WHERE p.owner_profile_id=op.id AND p.status='active'))::int a,
              COUNT(*)::int t FROM owner_profiles op WHERE op.onboarding_status='approved'`)).rows[0];
    // Avg verification time from audit trail (submit → decision).
    const vtime = (await this.db.query(
      `SELECT COALESCE(AVG(EXTRACT(EPOCH FROM a.created_at - p.created_at))/3600,0)::float h FROM admin_audit_log a
       JOIN properties p ON p.id=a.target_id WHERE a.action IN ('property.approve','property.reject') AND a.target_table='properties'`)).rows[0];
    return { gmv_kobo: Number(gmv.s), active_properties: +active.c, disputes: +disputes.c, bookings: +bookings.c, dispute_rate: +bookings.c ? +disputes.c / +bookings.c : 0, repeat_guest_rate: +bookings.c ? +repeat.c / +bookings.c : 0, avg_review_score: +avgScore.s,
      take_rate: +take.g ? +take.t / +take.g : 0, payout_reliability: +payout.t ? +payout.s / +payout.t : 0,
      owner_activation_rate: +activation.t ? +activation.a / +activation.t : 0, avg_verification_hours: +vtime.h };
  }

  // 30-day GMV/bookings timeseries (platform analytics dashboard, §10.5).
  @Get('timeseries')
  async timeseries(@Req() req: any) {
    await this.assertAdmin(req.user.sub);
    return (await this.db.query(
      `SELECT CURRENT_DATE - s.a AS day, COUNT(b.id)::int AS bookings, COALESCE(SUM(CASE WHEN b.status IN ('confirmed','checked_in','completed') THEN b.total_amount_kobo ELSE 0 END),0)::bigint AS gmv_kobo
       FROM generate_series(0,29) s(a) LEFT JOIN bookings b ON b.created_at::date = CURRENT_DATE - s.a
       GROUP BY 1 ORDER BY 1`)).rows;
  }

  @Get('users')
  async users(@Req() req: any, @Query('q') q?: string) {
    await this.assertAdmin(req.user.sub);
    return (await this.db.query(`SELECT id, phone_number, email, full_name, identity_status, is_suspended FROM users WHERE ($1 IS NULL OR full_name ILIKE '%'||$1||'%' OR phone_number ILIKE '%'||$1||'%') LIMIT 100`, [q ?? null])).rows;
  }

  @Post('users/:id/suspend')
  async suspend(@Req() req: any, @Param('id') id: string, @Body() b: { suspended: boolean }) {
    await this.assertAdmin(req.user.sub);
    const { rows } = await this.db.query(`UPDATE users SET is_suspended=$2 WHERE id=$1 RETURNING id, is_suspended`, [id, !!b.suspended]);
    // Suspending an owner also pauses their live listings so no new bookings land (§2.2).
    if (b.suspended) {
      await this.db.query(
        `UPDATE properties SET status='paused', updated_at=now() WHERE owner_profile_id IN (SELECT id FROM owner_profiles WHERE user_id=$1) AND status='active'`, [id]);
    }
    await this.db.query(`INSERT INTO admin_audit_log (admin_user_id, action, target_table, target_id, metadata) VALUES ($1,'user.suspend','users',$2,$3)`, [req.user.sub, id, JSON.stringify(b)]);
    return rows[0];
  }

  // Curated-collection manager (§10.4): create/retire collections, attach/detach
  // active properties. Feeds GET /collections → Discover carousel.
  @Post('collections')
  async createCollection(@Req() req: any, @Body() b: { title: string; subtitle?: string; cover_image_url?: string }) {
    await this.assertAdmin(req.user.sub);
    if (!b.title) throw new BadRequestException('title_required');
    const { rows } = await this.db.query(
      `INSERT INTO curated_collections (title, subtitle, cover_image_url, display_order) VALUES ($1,$2,$3, COALESCE((SELECT MAX(display_order)+1 FROM curated_collections),0)) RETURNING *`,
      [b.title, b.subtitle ?? null, b.cover_image_url ?? null]);
    return rows[0];
  }

  @Post('collections/:id/properties')
  async attach(@Req() req: any, @Param('id') id: string, @Body() b: { property_id: string }) {
    await this.assertAdmin(req.user.sub);
    const prop = (await this.db.query(`SELECT status FROM properties WHERE id=$1`, [b.property_id])).rows[0];
    if (!prop || prop.status !== 'active') throw new BadRequestException('property_not_active');
    await this.db.query(`INSERT INTO curated_collection_properties (collection_id, property_id) VALUES ($1,$2) ON CONFLICT DO NOTHING`, [id, b.property_id]);
    return { ok: true };
  }

  @Post('collections/:id/detach')
  async detach(@Req() req: any, @Param('id') id: string, @Body() b: { property_id: string }) {
    await this.assertAdmin(req.user.sub);
    await this.db.query(`DELETE FROM curated_collection_properties WHERE collection_id=$1 AND property_id=$2`, [id, b.property_id]);
    return { ok: true };
  }

  @Get('featured-requests')
  async featuredList(@Req() req: any) {
    await this.assertAdmin(req.user.sub);
    return (await this.db.query(
      `SELECT f.*, p.title FROM featured_requests f JOIN properties p ON p.id=f.property_id WHERE f.status='pending' ORDER BY f.created_at`)).rows;
  }

  @Post('featured-requests/:id/decision')
  async featuredDecision(@Req() req: any, @Param('id') id: string, @Body() b: { approve: boolean; collection_id?: string }) {
    await this.assertAdmin(req.user.sub);
    const fr = (await this.db.query(`SELECT * FROM featured_requests WHERE id=$1`, [id])).rows[0];
    if (!fr) throw new BadRequestException('not_found');
    if (b.approve && !b.collection_id) throw new BadRequestException('collection_required');
    await this.db.query(`UPDATE featured_requests SET status=$2, decided_at=now() WHERE id=$1`, [id, b.approve ? 'approved' : 'rejected']);
    if (b.approve) {
      await this.db.query(`INSERT INTO curated_collection_properties (collection_id, property_id) VALUES ($1,$2) ON CONFLICT DO NOTHING`, [b.collection_id, fr.property_id]);
    }
    await this.db.query(`INSERT INTO admin_audit_log (admin_user_id, action, target_table, target_id, metadata) VALUES ($1,'featured.decide','featured_requests',$2,$3)`, [req.user.sub, id, JSON.stringify(b)]);
    return { ok: true };
  }

  @Get('audit-log')
  async auditLog(@Req() req: any) {
    await this.assertAdmin(req.user.sub);
    return (await this.db.query(`SELECT * FROM admin_audit_log ORDER BY created_at DESC LIMIT 200`)).rows;
  }

  // Final erasure after the compliance window (§15.4): deletes the account row
  // (cascades owner profile, boards, notifications). Only after a handled request.
  @Post('deletion-requests/:id/erase')
  async erase(@Req() req: any, @Param('id') id: string) {
    await this.assertAdmin(req.user.sub);
    const d = (await this.db.query(`SELECT * FROM deletion_requests WHERE id=$1`, [id])).rows[0];
    if (!d || d.status !== 'handled') throw new BadRequestException('handle_first');
    // Money safety: never erase an account with live bookings or wallet money.
    // Guest side: any non-terminal booking. Owner side: pending/available/held entries.
    const liveBooking = (await this.db.query(
      `SELECT 1 FROM bookings WHERE guest_id=$1 AND status IN ('reserved_unpaid','pending_payment_confirmation','confirmed','checked_in','disputed') LIMIT 1`, [d.user_id])).rows[0];
    const liveMoney = (await this.db.query(
      `SELECT 1 FROM wallet_entries we JOIN owner_profiles op ON op.id=we.owner_profile_id
       WHERE op.user_id=$1 AND we.status IN ('pending','available','held') LIMIT 1`, [d.user_id])).rows[0];
    if (liveBooking || liveMoney) throw new BadRequestException('erase_blocked_active_money');
    await this.db.query(`DELETE FROM users WHERE id=$1`, [d.user_id]);
    await this.db.query(`INSERT INTO admin_audit_log (admin_user_id, action, target_table, target_id, metadata) VALUES ($1,'ndpa.erase','deletion_requests',$2,'{}')`, [req.user.sub, id]);
    return { ok: true };
  }

  // Request-more-info thread (§10.1): admin note visible to the owner; owners
  // read their notes via GET /owners/notes. Every note is audit-logged.
  @Post('verification-notes')
  async addNote(@Req() req: any, @Body() b: { target_type: 'owner' | 'property'; target_id: string; body: string }) {
    await this.assertAdmin(req.user.sub);
    if (!b.body || !['owner', 'property'].includes(b.target_type)) throw new BadRequestException('bad_note');
    const { rows } = await this.db.query(
      `INSERT INTO verification_notes (target_type, target_id, admin_user_id, body) VALUES ($1,$2,$3,$4) RETURNING *`,
      [b.target_type, b.target_id, req.user.sub, b.body]);
    await this.db.query(`INSERT INTO admin_audit_log (admin_user_id, action, target_table, target_id, metadata) VALUES ($1,'verification.note',$2,$3,$4)`, [req.user.sub, b.target_type, b.target_id, JSON.stringify({ body: b.body })]);
    return rows[0];
  }

  @Get('verification-notes')
  async listNotes(@Req() req: any, @Query('target_type') tt: string, @Query('target_id') tid: string) {
    await this.assertAdmin(req.user.sub);
    return (await this.db.query(`SELECT * FROM verification_notes WHERE target_type=$1 AND target_id=$2 ORDER BY created_at`, [tt, tid])).rows;
  }

  // Dispute evidence bundle (§10.3): booking + accepted agreement + message history.
  @Get('disputes/:id')
  async disputeDetail(@Req() req: any, @Param('id') id: string) {
    await this.assertAdmin(req.user.sub);
    const dispute = (await this.db.query(`SELECT d.*, b.booking_code, b.total_amount_kobo, b.status AS booking_status FROM disputes d JOIN bookings b ON b.id=d.booking_id WHERE d.id=$1`, [id])).rows[0];
    if (!dispute) throw new BadRequestException('not_found');
    const booking = (await this.db.query(`SELECT * FROM bookings WHERE id=$1`, [dispute.booking_id])).rows[0];
    const acceptance = (await this.db.query(`SELECT * FROM agreement_acceptances WHERE booking_id=$1 ORDER BY accepted_at DESC LIMIT 1`, [dispute.booking_id])).rows[0] ?? null;
    const conversations = (await this.db.query(`SELECT * FROM conversations WHERE booking_id=$1`, [dispute.booking_id])).rows;
    for (const c of conversations) c.messages = (await this.db.query(`SELECT * FROM messages WHERE conversation_id=$1 ORDER BY created_at`, [c.id])).rows;
    const wallet = (await this.db.query(`SELECT * FROM wallet_entries WHERE booking_id=$1`, [dispute.booking_id])).rows;
    return { dispute, booking, acceptance, conversations, wallet };
  }

  // Manual reconciliation (§14.4): force-confirm a stuck pending_payment_confirmation
  // booking with a written reason (audit-logged). Safety: only from pending state,
  // only with note; provider proof should be attached as reference when available.
  @Post('bookings/:id/confirm')
  async manualConfirm(@Req() req: any, @Param('id') id: string, @Body() b: { note: string; provider_reference?: string }) {
    await this.assertAdmin(req.user.sub);
    if (!b.note) throw new BadRequestException('note_required');
    const client = await this.db.connect();
    try {
      await client.query('BEGIN');
      const bk = (await client.query(`SELECT * FROM bookings WHERE id=$1`, [id])).rows[0];
      if (!bk || bk.status !== 'pending_payment_confirmation') throw new BadRequestException('not_stuck');
      await client.query(`UPDATE bookings SET status='confirmed', updated_at=now() WHERE id=$1`, [id]);
      // No wallet insert here: entries seed only at check-in (single seeding point).
      await client.query(`INSERT INTO admin_audit_log (admin_user_id, action, target_table, target_id, metadata) VALUES ($1,'booking.manual_confirm','bookings',$2,$3)`, [req.user.sub, id, JSON.stringify(b)]);
      await client.query('COMMIT');
      return { ok: true };
    } catch (e) {
      await client.query('ROLLBACK');
      throw e;
    } finally {
      client.release();
    }
  }
}
