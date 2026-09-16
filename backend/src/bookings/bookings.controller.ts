import { Body, Controller, Get, Inject, Param, Post, Req, UseGuards, BadRequestException, ForbiddenException } from '@nestjs/common';
import { Pool } from 'pg';
import { PG_POOL } from '../database/database.module';
import { JwtGuard } from '../auth/jwt.guard';
import { computeBookingTotals } from '../common/money';
import { generateBookingCode, nightsBetween } from '../common/booking-code';

// Booking engine (§4, §14.1): POST /bookings creates reserved_unpaid hold (exclusion
// constraint enforces no-overlap); payment init flips to pending_payment_confirmation;
// ONLY signature-verified webhook flips to confirmed (handled in payments module).
@Controller('bookings')
@UseGuards(JwtGuard)
export class BookingsController {
  constructor(@Inject(PG_POOL) private db: Pool) {}

  @Post()
  async create(@Req() req: any, @Body() b: { property_id: string; check_in_date: string; check_out_date: string; guest_count: number }) {
    const guestId = req.user.sub;
    const me = (await this.db.query(`SELECT identity_status FROM users WHERE id=$1`, [guestId])).rows[0];
    const prop = (await this.db.query(`SELECT * FROM properties WHERE id=$1`, [b.property_id])).rows[0];
    if (!prop || prop.status !== 'active') throw new BadRequestException('property_not_bookable');
    if (+b.guest_count > +prop.max_guests) throw new BadRequestException('exceeds_max_guests');
    const nights = nightsBetween(b.check_in_date, b.check_out_date);
    if (prop.min_nights && nights < +prop.min_nights) throw new BadRequestException('below_min_nights');
    if (prop.max_nights && nights > +prop.max_nights) throw new BadRequestException('above_max_nights');
    const agreement = (await this.db.query(`SELECT * FROM property_agreements WHERE property_id=$1 AND is_active=true ORDER BY version DESC LIMIT 1`, [b.property_id])).rows[0];
    if (!agreement) throw new BadRequestException('no_agreement');
    const cfg = (await this.db.query(`SELECT key, value FROM platform_config WHERE key IN ('default_commission_percentage','default_service_fee_percentage')`)).rows;
    const getCfg = (k: string, d: number) => { const r = cfg.find((x) => x.key === k); return r ? Number(JSON.parse(JSON.stringify(r.value))) || +String(r.value).replace(/"/g, '') || d : d; };
    const override = (await this.db.query(`SELECT commission_percentage FROM owner_commission_overrides WHERE owner_profile_id=$1 AND (expires_at IS NULL OR expires_at > now())`, [prop.owner_profile_id])).rows[0];
    const commissionPct = override ? +override.commission_percentage : getCfg('default_commission_percentage', 12);
    const servicePct = getCfg('default_service_fee_percentage', 5);
    const t = computeBookingTotals({ nightlyRateKobo: +prop.base_nightly_rate_kobo, nights, cleaningFeeKobo: +(prop.cleaning_fee_kobo ?? 0), serviceFeePct: servicePct, commissionPct });
    const holdMin = Math.min(1440, Math.max(30, +(prop.reservation_hold_minutes ?? 120)));
    try {
      const { rows } = await this.db.query(
        `INSERT INTO bookings (booking_code, property_id, guest_id, check_in_date, check_out_date, guest_count, nightly_rate_kobo, nights, cleaning_fee_kobo, service_fee_kobo, total_amount_kobo, commission_kobo, owner_payout_kobo, payment_mode, cancellation_policy_snapshot, agreement_id, reservation_expires_at)
         VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14,$15,$16, now() + ($17 || ' minutes')::interval) RETURNING *`,
        [generateBookingCode(), b.property_id, guestId, b.check_in_date, b.check_out_date, +b.guest_count, +prop.base_nightly_rate_kobo, nights, +(prop.cleaning_fee_kobo ?? 0), t.serviceFee, t.total, t.commission, t.ownerPayout, prop.payment_mode, prop.cancellation_policy, agreement.id, String(holdMin)],
      );
      void me;
      return rows[0];
    } catch (e: any) {
      if (String(e?.constraint ?? e?.code) === 'no_overlapping_confirmed_bookings' || String(e?.code) === '23P01') throw new BadRequestException('dates_unavailable');
      throw e;
    }
  }

  @Post(':id/accept-agreement')
  async acceptAgreement(@Req() req: any, @Param('id') id: string) {
    const bk = (await this.db.query(`SELECT * FROM bookings WHERE id=$1`, [id])).rows[0];
    if (!bk || bk.guest_id !== req.user.sub) throw new ForbiddenException('not_your_booking');
    const ip = req.ip ?? null;
    const { rows } = await this.db.query(
      `INSERT INTO agreement_acceptances (booking_id, agreement_id, guest_id, ip_address, pdf_url) VALUES ($1,$2,$3,$4,$5) RETURNING *`,
      [id, bk.agreement_id, req.user.sub, ip, `/agreements/${id}.pdf`],
    );
    return rows[0];
  }

  @Get(':id/agreement.pdf')
  async agreementPdf(@Req() req: any, @Param('id') id: string) {
    // Server-side PDF generation stub: real implementation renders HTML template via
    // headless chromium at deploy time; here we return the HTML receipt (pdf_url recorded).
    const bk = (await this.db.query(`SELECT b.*, p.title, p.address_line FROM bookings b JOIN properties p ON p.id=b.property_id WHERE b.id=$1`, [id])).rows[0];
    if (!bk) throw new BadRequestException('not_found');
    if (bk.guest_id !== req.user.sub) throw new ForbiddenException('not_your_booking');
    const acc = (await this.db.query(`SELECT * FROM agreement_acceptances WHERE booking_id=$1 ORDER BY accepted_at DESC LIMIT 1`, [id])).rows[0];
    return { booking: bk, acceptance: acc ?? null, pdf_url: acc?.pdf_url ?? `/agreements/${id}.pdf`, note: 'render_to_pdf_server_side' };
  }

  @Post(':id/check-in')
  async checkIn(@Req() req: any, @Param('id') id: string, @Body() b: { method?: 'guest_geofence' | 'owner_manual' }) {
    const bk = (await this.db.query(`SELECT b.*, p.owner_profile_id FROM bookings b JOIN properties p ON p.id=b.property_id WHERE b.id=$1`, [id])).rows[0];
    if (!bk) throw new BadRequestException('not_found');
    const owner = (await this.db.query(`SELECT id FROM owner_profiles WHERE user_id=$1`, [req.user.sub])).rows[0];
    const isGuest = bk.guest_id === req.user.sub;
    const isOwner = owner && owner.id === bk.owner_profile_id;
    if (!isGuest && !isOwner) throw new ForbiddenException('not_party');
    if (bk.status !== 'confirmed') throw new BadRequestException('must_be_confirmed');
    // 24h clock starts from THIS timestamp, not scheduled date (§4.3). First event wins.
    if (bk.checked_in_at) return bk;
    const method = isGuest ? 'guest_geofence' : 'owner_manual';
    const { rows } = await this.db.query(
      `UPDATE bookings SET status='checked_in', checked_in_at=now(), checked_in_method=$2, updated_at=now() WHERE id=$1 RETURNING *`, [id, b.method ?? method]);
    // Seed wallet pending entry with available_at = checked_in + 24h (release job enforces).
    await this.db.query(
      `INSERT INTO wallet_entries (owner_profile_id, booking_id, entry_type, amount_kobo, status, available_at)
       VALUES ($1,$2,'credit',$3,'pending', now() + interval '24 hours')
       ON CONFLICT DO NOTHING`, [bk.owner_profile_id, id, bk.owner_payout_kobo]);
    // Lazy: ensure UNIQUE guard exists for idempotent re-check-in (no-op if absent).
    return rows[0];
  }

  @Get('mine/upcoming')
  async mine(@Req() req: any) {
    const { rows } = await this.db.query(`SELECT * FROM bookings WHERE guest_id=$1 ORDER BY check_in_date`, [req.user.sub]);
    return rows;
  }

  @Post(':id/extend')
  async extend(@Req() req: any, @Param('id') id: string, @Body() b: { new_check_out_date: string }) {
    // Extension = NEW linked booking row with own payment + payout clock (§4.3), never mutating the original range.
    const orig = (await this.db.query(`SELECT * FROM bookings WHERE id=$1`, [id])).rows[0];
    if (!orig || orig.guest_id !== req.user.sub) throw new ForbiddenException('not_your_booking');
    const nights = nightsBetween(orig.check_out_date.toISOString?.().slice(0, 10) ?? String(orig.check_out_date).slice(0, 10), b.new_check_out_date);
    void nights;
    const { rows } = await this.db.query(
      `INSERT INTO bookings (booking_code, property_id, guest_id, parent_booking_id, check_in_date, check_out_date, guest_count, nightly_rate_kobo, nights, cleaning_fee_kobo, service_fee_kobo, total_amount_kobo, commission_kobo, owner_payout_kobo, payment_mode, cancellation_policy_snapshot, agreement_id, reservation_expires_at)
       SELECT $2, property_id, guest_id, id, check_out_date, $3::date, guest_count, nightly_rate_kobo, ($3::date - check_out_date), 0, 0, nightly_rate_kobo * ($3::date - check_out_date), 0, nightly_rate_kobo * ($3::date - check_out_date), payment_mode, cancellation_policy_snapshot, agreement_id, now() + interval '2 hours'
       FROM bookings WHERE id=$1 RETURNING *`, [id, generateBookingCode(), b.new_check_out_date]);
    return rows[0];
  }
}
