import { Body, Controller, Get, Inject, Param, Post, Query, Req, UseGuards, BadRequestException, ForbiddenException } from '@nestjs/common';
import { Pool } from 'pg';
import { PG_POOL } from '../database/database.module';
import { JwtGuard } from '../auth/jwt.guard';
import { computeBookingTotals, computeDeposit, splitLongStayPayout } from '../common/money';
import { refundBasisPoints } from '../common/cancellation';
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
    // Deposit mode (§4.4): percentage at booking, balance due N days pre-check-in.
    let depositKobo: number | null = null;
    let balanceDueAt: string | null = null;
    if (prop.payment_mode === 'deposit') {
      const pct = Math.min(50, Math.max(20, +(prop.deposit_percentage ?? 30)));
      depositKobo = computeDeposit(t.total, pct).deposit;
      balanceDueAt = new Date(new Date(b.check_in_date + 'T00:00:00Z').getTime() - (+(prop.balance_due_days_before ?? 3)) * 86400000).toISOString();
    }
    // Booking-code collisions (6-char space) retry instead of 500ing.
    let lastErr: any = null;
    for (let attempt = 0; attempt < 3; attempt++) {
      try {
        const { rows } = await this.db.query(
          `INSERT INTO bookings (booking_code, property_id, guest_id, check_in_date, check_out_date, guest_count, nightly_rate_kobo, nights, cleaning_fee_kobo, service_fee_kobo, total_amount_kobo, commission_kobo, owner_payout_kobo, payment_mode, deposit_amount_kobo, balance_due_at, cancellation_policy_snapshot, agreement_id, reservation_expires_at)
           VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14,$15,$16,$17,$18, now() + ($19 || ' minutes')::interval) RETURNING *`,
          [generateBookingCode(), b.property_id, guestId, b.check_in_date, b.check_out_date, +b.guest_count, +prop.base_nightly_rate_kobo, nights, +(prop.cleaning_fee_kobo ?? 0), t.serviceFee, t.total, t.commission, t.ownerPayout, prop.payment_mode, depositKobo, balanceDueAt, prop.cancellation_policy, agreement.id, String(holdMin)],
        );
        void me;
        return rows[0];
      } catch (e: any) {
        if (String(e?.constraint ?? e?.code) === 'no_overlapping_confirmed_bookings' || String(e?.code) === '23P01') throw new BadRequestException('dates_unavailable');
        if (String(e?.code) === '23505') { lastErr = e; continue; } // booking_code (or similar) collision → retry
        throw e;
      }
    }
    throw lastErr ?? new BadRequestException('booking_failed');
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
    // Print-ready HTML receipt: at deploy, headless chromium renders this exact
    // template to PDF (server-side, §11.4 — no e-sign vendor; checkbox+timestamp
    // record, not multi-party signing). Binary PDF generation needs chromium at
    // deploy; until then clients print-to-PDF this HTML. No placeholder data.
    const bk = (await this.db.query(
      `SELECT b.*, p.title, p.address_line, pa.check_in_time, pa.check_out_time, pa.house_rules, pa.utility_terms, pa.damage_deposit_kobo, pa.custom_clauses, pa.version
       FROM bookings b JOIN properties p ON p.id=b.property_id JOIN property_agreements pa ON pa.id=b.agreement_id WHERE b.id=$1`, [id])).rows[0];
    if (!bk) throw new BadRequestException('not_found');
    const owner = (await this.db.query(`SELECT id FROM owner_profiles WHERE user_id=$1`, [req.user.sub])).rows[0];
    if (bk.guest_id !== req.user.sub && !owner) throw new ForbiddenException('not_party');
    const acc = (await this.db.query(`SELECT * FROM agreement_acceptances WHERE booking_id=$1 ORDER BY accepted_at DESC LIMIT 1`, [id])).rows[0];
    const rules = (Array.isArray(bk.house_rules) ? bk.house_rules : []).map((r: any) => `<li>${String(r.label ?? r.code ?? r)}</li>`).join('');
    const html = `<!doctype html><html><head><meta charset="utf-8"><title>Stay Agreement ${bk.booking_code}</title></head><body style="font-family:Georgia,serif;max-width:640px;margin:40px auto;color:#211F1C">` +
      `<h1>Stay Agreement — ${bk.booking_code}</h1><p><strong>${bk.title}</strong> · v${bk.version} of property agreement</p>` +
      `<p>Guest ${bk.guest_id} · ${bk.check_in_date} → ${bk.check_out_date} · ${bk.nights} nights · ${bk.guest_count} guests</p>` +
      `<p>Check-in ${bk.check_in_time} · Check-out ${bk.check_out_time}</p><h2>House rules</h2><ul>${rules}</ul>` +
      `<p>Utilities: ${bk.utility_terms ?? '—'}</p><p>Damage deposit (kobo): ${bk.damage_deposit_kobo}</p><p>${bk.custom_clauses ?? ''}</p>` +
      `<hr><p>Accepted: ${acc ? `${acc.accepted_at} · IP ${acc.ip_address}` : 'NOT YET ACCEPTED'}</p></body></html>`;
    return { html, pdf_url: acc?.pdf_url ?? `/agreements/${id}.pdf`, accepted: !!acc, render: 'chromium_html_to_pdf_at_deploy' };
  }

  @Post(':id/check-in')
  async checkIn(@Req() req: any, @Param('id') id: string, @Body() b: { method?: 'guest_geofence' | 'owner_manual'; lat?: number; lng?: number }) {
    const bk = (await this.db.query(`SELECT b.*, p.owner_profile_id FROM bookings b JOIN properties p ON p.id=b.property_id WHERE b.id=$1`, [id])).rows[0];
    if (!bk) throw new BadRequestException('not_found');
    const owner = (await this.db.query(`SELECT id FROM owner_profiles WHERE user_id=$1`, [req.user.sub])).rows[0];
    const isGuest = bk.guest_id === req.user.sub;
    const isOwner = owner && owner.id === bk.owner_profile_id;
    if (!isGuest && !isOwner) throw new ForbiddenException('not_party');
    if (bk.status !== 'confirmed') throw new BadRequestException('must_be_confirmed');
    // 24h clock starts from THIS timestamp, not scheduled date (§4.3). First event wins.
    if (bk.checked_in_at) return bk;
    const method = b.method ?? (isGuest ? 'guest_geofence' : 'owner_manual');
    // Geofence (§4.3): guest self check-in with coords must be within 500m of the
    // property (PostGIS geography, server-side). Coords optional — absent coords
    // still record the event (method auditable); owner_manual is always exempt.
    if (method === 'guest_geofence' && b.lat !== undefined && b.lng !== undefined) {
      const near = (await this.db.query(
        `SELECT 1 FROM properties WHERE id=$1 AND ST_DWithin(geo_point, ST_SetSRID(ST_MakePoint($2,$3),4326)::geography, 500)`,
        [bk.property_id, +b.lng, +b.lat])).rows[0];
      if (!near) throw new BadRequestException('outside_geofence');
    }
    const { rows } = await this.db.query(
      `UPDATE bookings SET status='checked_in', checked_in_at=now(), checked_in_method=$2, updated_at=now() WHERE id=$1 RETURNING *`, [id, b.method ?? method]);
    // Seed wallet pending entries with available_at = checked_in + 24h for the
    // first chunk, +28d per further chunk for 28+ night stays (§4.3 long-stay rule).
    // Single guarded INSERT: concurrent double-taps seed exactly once (NOT EXISTS
    // evaluated once for the whole chunk set, not per chunk).
    const chunks = splitLongStayPayout(Number(bk.owner_payout_kobo), Number(bk.nights));
    const placeholders = chunks.map((_, i) => `($${3 + i}, ${24 + i * 28 * 24})`).join(',');
    await this.db.query(
      `INSERT INTO wallet_entries (owner_profile_id, booking_id, entry_type, amount_kobo, status, available_at)
       SELECT $1, $2, 'credit', v.amt, 'pending', now() + (v.hrs || ' hours')::interval
       FROM (VALUES ${placeholders}) AS v(amt, hrs)
       WHERE NOT EXISTS (SELECT 1 FROM wallet_entries w WHERE w.booking_id=$2 AND w.entry_type='credit' AND w.status IN ('pending','available','held'))
       ON CONFLICT DO NOTHING`,
      [bk.owner_profile_id, id, ...chunks],
    );
    return rows[0];
  }

  // Request-to-book owner decision (§7.4.5 + migration 002). Approve unlocks
  // payment init; decline cancels. Auto-expiry still applies if owner is silent.
  @Post(':id/approve')
  async approve(@Req() req: any, @Param('id') id: string) {
    const bk = (await this.db.query(`SELECT b.*, p.owner_profile_id, p.booking_mode FROM bookings b JOIN properties p ON p.id=b.property_id WHERE b.id=$1`, [id])).rows[0];
    if (!bk) throw new BadRequestException('not_found');
    const owner = (await this.db.query(`SELECT id FROM owner_profiles WHERE user_id=$1`, [req.user.sub])).rows[0];
    if (!owner || owner.id !== bk.owner_profile_id) throw new ForbiddenException('not_your_listing');
    if (bk.status !== 'reserved_unpaid') throw new BadRequestException('not_pending_request');
    const { rows } = await this.db.query(
      `UPDATE bookings SET owner_decision='approved', owner_decided_at=now(), updated_at=now() WHERE id=$1 AND status='reserved_unpaid' RETURNING *`, [id]);
    if (!rows[0]) throw new BadRequestException('not_pending_request');
    await this.db.query(`INSERT INTO notifications (user_id, channel, event, title, body, status) VALUES ($1,'in_app','request_approved','Request approved','The owner approved your request — complete payment before the countdown ends.','sent')`, [bk.guest_id]);
    return rows[0];
  }

  @Post(':id/decline')
  async decline(@Req() req: any, @Param('id') id: string) {
    const bk = (await this.db.query(`SELECT b.*, p.owner_profile_id FROM bookings b JOIN properties p ON p.id=b.property_id WHERE b.id=$1`, [id])).rows[0];
    if (!bk) throw new BadRequestException('not_found');
    const owner = (await this.db.query(`SELECT id FROM owner_profiles WHERE user_id=$1`, [req.user.sub])).rows[0];
    if (!owner || owner.id !== bk.owner_profile_id) throw new ForbiddenException('not_your_listing');
    if (bk.status !== 'reserved_unpaid') throw new BadRequestException('not_pending_request');
    const { rows } = await this.db.query(
      `UPDATE bookings SET status='cancelled_by_owner', owner_decision='declined', owner_decided_at=now(), updated_at=now() WHERE id=$1 AND status='reserved_unpaid' RETURNING *`, [id]);
    if (!rows[0]) throw new BadRequestException('not_pending_request');
    return rows[0];
  }

  // Cancellation (§8.6): refund basis points from the policy snapshot; no-shows
  // never refund. Ledger entries for the booking are reversed; provider refund
  // execution requires live keys (flagged — response carries refund_due_kobo).
  @Post(':id/cancel')
  async cancel(@Req() req: any, @Param('id') id: string, @Body() b: { no_show?: boolean }) {
    const bk = (await this.db.query(`SELECT b.*, p.owner_profile_id FROM bookings b JOIN properties p ON p.id=b.property_id WHERE b.id=$1`, [id])).rows[0];
    if (!bk) throw new BadRequestException('not_found');
    const owner = (await this.db.query(`SELECT id FROM owner_profiles WHERE user_id=$1`, [req.user.sub])).rows[0];
    const isGuest = bk.guest_id === req.user.sub;
    const isOwner = !!owner && owner.id === bk.owner_profile_id;
    if (!isGuest && !isOwner) throw new ForbiddenException('not_party');
    if (!['reserved_unpaid', 'pending_payment_confirmation', 'confirmed'].includes(bk.status)) throw new BadRequestException('not_cancellable');
    const msBefore = new Date(bk.check_in_date).getTime() - Date.now();
    const bps = refundBasisPoints(bk.cancellation_policy_snapshot, { isNoShow: !!b.no_show, msBeforeCheckIn: msBefore });
    const refundDue = Math.round((Number(bk.total_amount_kobo) * bps) / 10000);
    const client = await this.db.connect();
    try {
      await client.query('BEGIN');
      await client.query(`UPDATE bookings SET status=$2, updated_at=now() WHERE id=$1`, [id, isGuest ? 'cancelled_by_guest' : 'cancelled_by_owner']);
      await client.query(`UPDATE wallet_entries SET status='reversed', updated_at=now() WHERE booking_id=$1 AND status IN ('pending','held')`, [id]);
      const ownerUser = (await client.query(`SELECT user_id FROM owner_profiles WHERE id=$1`, [bk.owner_profile_id])).rows[0];
      await client.query(
        `INSERT INTO notifications (user_id, channel, event, title, body, status) VALUES
         ($1,'in_app','booking_cancelled','Booking cancelled','Booking ${bk.booking_code} was cancelled. Refund due (kobo): ${refundDue}.','sent'),
         ($2,'in_app','booking_cancelled','Booking cancelled','Booking ${bk.booking_code} was cancelled. Refund due (kobo): ${refundDue}.','sent')`,
        [bk.guest_id, ownerUser.user_id]);
      await client.query('COMMIT');
    } catch (e) { await client.query('ROLLBACK'); throw e; } finally { client.release(); }
    return { status: isGuest ? 'cancelled_by_guest' : 'cancelled_by_owner', refund_basis_points: bps, refund_due_kobo: refundDue, provider_refund: 'requires_live_provider_key' };
  }

  // Corporate-friendly receipt (Tobi persona, §5): full price breakdown + payment
  // references for a guest's own booking. Server-computed from stored snapshots.
  @Get(':id/receipt')
  async receipt(@Req() req: any, @Param('id') id: string) {
    const bk = (await this.db.query(
      `SELECT b.*, p.title AS property_title, l.city, l.state FROM bookings b
       JOIN properties p ON p.id=b.property_id JOIN locations l ON l.id=p.location_id WHERE b.id=$1`, [id])).rows[0];
    if (!bk || bk.guest_id !== req.user.sub) throw new ForbiddenException('not_your_booking');
    const payments = (await this.db.query(`SELECT provider, provider_reference, transaction_type, amount_kobo, status, created_at FROM payment_transactions WHERE booking_id=$1 ORDER BY created_at`, [id])).rows;
    return {
      booking_code: bk.booking_code, property: bk.property_title, city: bk.city,
      check_in: bk.check_in_date, check_out: bk.check_out_date, nights: bk.nights, guests: bk.guest_count,
      nightly_rate_kobo: bk.nightly_rate_kobo, cleaning_fee_kobo: bk.cleaning_fee_kobo, service_fee_kobo: bk.service_fee_kobo,
      total_amount_kobo: bk.total_amount_kobo, status: bk.status, payments,
    };
  }

  // Unified owner calendar feed (§8.2/8.4): bookings + manual blocks with property
  // titles across the portfolio in one range query (multi-property calendar UI).
  @Get('owner/calendar')
  async ownerCalendar(@Req() req: any, @Query('from') from: string, @Query('to') to: string) {
    const owner = (await this.db.query(`SELECT id FROM owner_profiles WHERE user_id=$1`, [req.user.sub])).rows[0];
    if (!owner) return { bookings: [], blocks: [] };
    const bookings = (await this.db.query(
      `SELECT b.id, b.booking_code, b.property_id, p.title, b.check_in_date, b.check_out_date, b.status
       FROM bookings b JOIN properties p ON p.id=b.property_id
       WHERE p.owner_profile_id=$1 AND b.date_range && daterange($2::date, $3::date, '[)')`, [owner.id, from, to])).rows;
    const blocks = (await this.db.query(
      `SELECT ab.id, ab.property_id, p.title, ab.start_date, ab.end_date, ab.reason FROM availability_blocks ab
       JOIN properties p ON p.id=ab.property_id WHERE p.owner_profile_id=$1
       AND daterange(ab.start_date, ab.end_date, '[]') && daterange($2::date, $3::date, '[)')`, [owner.id, from, to])).rows;
    return { bookings, blocks };
  }

  // Single booking detail for polling/receipts (§7.4 confirming state, §7.5 trips).
  // Party-only: guest, listing owner, or co-manager with any scope.
  @Get(':id')
  async detail(@Req() req: any, @Param('id') id: string) {
    const bk = (await this.db.query(`SELECT b.*, p.owner_profile_id FROM bookings b JOIN properties p ON p.id=b.property_id WHERE b.id=$1`, [id])).rows[0];
    if (!bk) throw new BadRequestException('not_found');
    const owner = (await this.db.query(`SELECT id FROM owner_profiles WHERE user_id=$1`, [req.user.sub])).rows[0];
    const mgr = owner ? null : (await this.db.query(`SELECT 1 FROM property_managers pm JOIN users u ON u.id=pm.user_id WHERE pm.property_id=$1 AND u.id=$2`, [bk.property_id, req.user.sub])).rows[0];
    if (bk.guest_id !== req.user.sub && (!owner || owner.id !== bk.owner_profile_id) && !mgr) throw new ForbiddenException('not_party');
    const { owner_profile_id: _op, ...safe } = bk;
    void _op;
    return safe;
  }

  @Get('mine/upcoming')
  async mine(@Req() req: any) {    const { rows } = await this.db.query(`SELECT * FROM bookings WHERE guest_id=$1 ORDER BY check_in_date`, [req.user.sub]);
    return rows;
  }

  // Owner action inbox (§8.2): pending request-to-book approvals on my properties.
  @Get('owner/requests')
  async ownerRequests(@Req() req: any) {
    const owner = (await this.db.query(`SELECT id FROM owner_profiles WHERE user_id=$1`, [req.user.sub])).rows[0];
    if (!owner) return [];
    const { rows } = await this.db.query(
      `SELECT b.* FROM bookings b JOIN properties p ON p.id=b.property_id
       WHERE p.owner_profile_id=$1 AND b.status='reserved_unpaid' ORDER BY b.reservation_expires_at`, [owner.id]);
    return rows;
  }

  // Owner pending-stays view (§8.5): reserved_unpaid + confirmed-not-checked-in, by check-in.
  @Get('owner/pending-stays')
  async pendingStays(@Req() req: any) {
    const owner = (await this.db.query(`SELECT id FROM owner_profiles WHERE user_id=$1`, [req.user.sub])).rows[0];
    if (!owner) return [];
    const { rows } = await this.db.query(
      `SELECT b.* FROM bookings b JOIN properties p ON p.id=b.property_id
       WHERE p.owner_profile_id=$1 AND b.status IN ('reserved_unpaid','confirmed') AND b.checked_in_at IS NULL ORDER BY b.check_in_date`, [owner.id]);
    return rows;
  }

  @Post(':id/extend')
  async extend(@Req() req: any, @Param('id') id: string, @Body() b: { new_check_out_date: string }) {
    // Extension = NEW linked booking row with own payment + payout clock (§4.3), never mutating the original range.
    // Take rate applies here too (commission + service computed, not zeroed).
    const orig = (await this.db.query(`SELECT * FROM bookings WHERE id=$1`, [id])).rows[0];
    if (!orig || orig.guest_id !== req.user.sub) throw new ForbiddenException('not_your_booking');
    if (!['confirmed', 'checked_in', 'completed'].includes(orig.status)) throw new BadRequestException('not_extendable');
    const from = orig.check_out_date.toISOString?.().slice(0, 10) ?? String(orig.check_out_date).slice(0, 10);
    const extraNights = nightsBetween(from, b.new_check_out_date);
    const cfg = (await this.db.query(`SELECT key, value FROM platform_config WHERE key IN ('default_commission_percentage','default_service_fee_percentage')`)).rows;
    const getCfg = (k: string, d: number) => { const r = cfg.find((x) => x.key === k); return r ? Number(JSON.parse(JSON.stringify(r.value))) || +String(r.value).replace(/"/g, '') || d : d; };
    const t = computeBookingTotals({ nightlyRateKobo: Number(orig.nightly_rate_kobo), nights: extraNights, cleaningFeeKobo: 0, serviceFeePct: getCfg('default_service_fee_percentage', 5), commissionPct: getCfg('default_commission_percentage', 12) });
    const { rows } = await this.db.query(
      `INSERT INTO bookings (booking_code, property_id, guest_id, parent_booking_id, check_in_date, check_out_date, guest_count, nightly_rate_kobo, nights, cleaning_fee_kobo, service_fee_kobo, total_amount_kobo, commission_kobo, owner_payout_kobo, payment_mode, cancellation_policy_snapshot, agreement_id, reservation_expires_at)
       VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14,$15,$16,$17, now() + interval '2 hours') RETURNING *`,
      [generateBookingCode(), orig.property_id, orig.guest_id, orig.id, orig.check_out_date, b.new_check_out_date, orig.guest_count, orig.nightly_rate_kobo, extraNights, 0, t.serviceFee, t.total, t.commission, t.ownerPayout, orig.payment_mode, orig.cancellation_policy_snapshot, orig.agreement_id]);
    return rows[0];
  }
}
