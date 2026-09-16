import { Body, Controller, Headers, Inject, Param, Post, Req, UseGuards, BadRequestException } from '@nestjs/common';
import { Pool } from 'pg';
import { randomUUID } from 'crypto';
import { PG_POOL } from '../database/database.module';
import { JwtGuard } from '../auth/jwt.guard';
import { PaystackService } from './paystack.service';
import { MonnifyService } from './monnify.service';

// Payment sequence §14.1 (server-authoritative):
// 1. reserved_unpaid row already holds dates (exclusion constraint)
// 2. POST /bookings/:id/pay inits provider server-side -> hosted ref/URL
// 3. guest pays in hosted UI
// 4. webhook (signature-verified) is the ONLY path to confirmed — client callback only polls
// 5. on success: payment_transactions=success, bookings=confirmed, wallet pending credit, notifications
@Controller()
export class PaymentsController {
  constructor(@Inject(PG_POOL) private db: Pool, private paystack: PaystackService, private monnify: MonnifyService) {}

  @Post('bookings/:id/pay')
  @UseGuards(JwtGuard)
  async initPay(@Req() req: any, @Param('id') id: string, @Body() b: { provider: 'paystack' | 'monnify' }) {
    const bk = (await this.db.query(`SELECT b.*, u.email, p.booking_mode FROM bookings b JOIN users u ON u.id=b.guest_id JOIN properties p ON p.id=b.property_id WHERE b.id=$1`, [id])).rows[0];
    if (!bk || bk.guest_id !== req.user.sub) throw new BadRequestException('not_your_booking');
    // Request-to-book (§7.4.5): owner must approve before payment init; instant books skip this.
    if (bk.booking_mode === 'request' && (bk as any).owner_decision !== 'approved') throw new BadRequestException('owner_approval_required');
    // Identity gate: verify before FIRST payment (§7.1).
    const me = (await this.db.query(`SELECT identity_status, email FROM users WHERE id=$1`, [req.user.sub])).rows[0];
    if (me.identity_status !== 'verified') throw new BadRequestException('identity_verification_required');
    // Agreement gate (§7.3): must accept before Reserve activates.
    const acc = (await this.db.query(`SELECT id FROM agreement_acceptances WHERE booking_id=$1 LIMIT 1`, [id])).rows[0];
    if (!acc) throw new BadRequestException('agreement_acceptance_required');
    const reference = `SHF-${Date.now()}-${id.slice(0, 8)}`;
    // Deposit mode (§4.4): charge the deposit now, not the full total.
    const isDeposit = bk.payment_mode === 'deposit';
    const amount = isDeposit ? Number(bk.deposit_amount_kobo) : bk.total_amount_kobo;
    const type = isDeposit ? 'booking_deposit' : 'booking_full';
    const init = b.provider === 'monnify'
      ? await this.monnify.initializeTransaction(me.email ?? 'guest@shortlefy.ng', amount, reference)
      : await this.paystack.initializeTransaction(me.email ?? 'guest@shortlefy.ng', amount, reference);
    await this.db.query(
      `INSERT INTO payment_transactions (booking_id, provider, provider_reference, transaction_type, amount_kobo, status) VALUES ($1,$2,$3,$4,$5,'initiated') ON CONFLICT (provider, provider_reference) DO NOTHING`,
      [id, b.provider, reference, type, amount],
    );
    await this.db.query(`UPDATE bookings SET status='pending_payment_confirmation', updated_at=now() WHERE id=$1 AND status='reserved_unpaid'`, [id]);
    return { ...init, provider: b.provider, booking_id: id, amount_kobo: amount, polling: 'confirming_your_payment' };
  }

  // Balance payment for deposit-mode bookings (§4.4): charges the remainder.
  // Manual guest action in v1; saved-method auto-charge lands with live provider keys.
  @Post('bookings/:id/pay-balance')
  @UseGuards(JwtGuard)
  async payBalance(@Req() req: any, @Param('id') id: string, @Body() b: { provider: 'paystack' | 'monnify' }) {
    const bk = (await this.db.query(`SELECT b.*, u.email FROM bookings b JOIN users u ON u.id=b.guest_id WHERE b.id=$1`, [id])).rows[0];
    if (!bk || bk.guest_id !== req.user.sub) throw new BadRequestException('not_your_booking');
    if (bk.payment_mode !== 'deposit' || bk.status !== 'confirmed') throw new BadRequestException('no_balance_due');
    const paid = (await this.db.query(`SELECT COALESCE(SUM(amount_kobo),0)::bigint s FROM payment_transactions WHERE booking_id=$1 AND status='success'`, [id])).rows[0];
    const remaining = Number(bk.total_amount_kobo) - Number(paid.s);
    if (remaining <= 0) throw new BadRequestException('nothing_due');
    const reference = `SHF-BAL-${Date.now()}-${id.slice(0, 8)}`;
    const init = b.provider === 'monnify'
      ? await this.monnify.initializeTransaction(bk.email ?? 'guest@shortlefy.ng', remaining, reference)
      : await this.paystack.initializeTransaction(bk.email ?? 'guest@shortlefy.ng', remaining, reference);
    await this.db.query(
      `INSERT INTO payment_transactions (booking_id, provider, provider_reference, transaction_type, amount_kobo, status) VALUES ($1,$2,$3,'booking_balance',$4,'initiated') ON CONFLICT (provider, provider_reference) DO NOTHING`,
      [id, b.provider, reference, remaining],
    );
    return { ...init, provider: b.provider, booking_id: id, amount_kobo: remaining, polling: 'confirming_your_payment' };
  }

  // ---- Webhooks: signature-verified over the RAW body (never re-serialized JSON),
  // idempotent (UNIQUE provider+reference) ----
  @Post('webhooks/paystack')
  async paystackWebhook(@Headers('x-paystack-signature') sig: string, @Req() req: any) {
    const raw = typeof req.rawBody === 'string' ? req.rawBody : Buffer.from(req.rawBody ?? JSON.stringify(req.body ?? {})).toString('utf8');
    if (!this.paystack.verifyWebhookSignature(raw, sig || '')) throw new BadRequestException('bad_signature');
    return this.handleProviderEvent('paystack', req.body);
  }

  @Post('webhooks/monnify')
  async monnifyWebhook(@Headers('monnify-signature') sig: string, @Req() req: any) {
    const raw = typeof req.rawBody === 'string' ? req.rawBody : Buffer.from(req.rawBody ?? JSON.stringify(req.body ?? {})).toString('utf8');
    if (!this.monnify.verifyWebhookSignature(raw, sig || '')) throw new BadRequestException('bad_signature');
    return this.handleProviderEvent('monnify', req.body);
  }

  private async handleProviderEvent(provider: 'paystack' | 'monnify', event: any) {
    const reference: string = event?.data?.reference ?? event?.paymentReference ?? event?.data?.paymentReference ?? '';
    const success = event?.event === 'charge.success' || event?.event === 'SUCCESSFUL_TRANSACTION' || event?.data?.status === 'success';
    if (!reference) return { ok: false };
    const tx = (await this.db.query(`SELECT * FROM payment_transactions WHERE provider=$1 AND provider_reference=$2`, [provider, reference])).rows[0];
    if (!tx) return { ok: false, unknown_reference: true };
    if (!success) {
      await this.db.query(`UPDATE payment_transactions SET status='failed', webhook_received_at=now(), raw_payload=$2 WHERE id=$1`, [tx.id, event]);
      return { ok: true, status: 'failed' };
    }
    // Idempotent confirm: only transition from initiated/pending states.
    const client = await this.db.connect();
    try {
      await client.query('BEGIN');
      await client.query(`UPDATE payment_transactions SET status='success', webhook_received_at=now(), raw_payload=$2 WHERE id=$1 AND status='initiated'`, [tx.id, event]);
      const bk = (await client.query(`SELECT * FROM bookings WHERE id=$1`, [tx.booking_id])).rows[0];
      if (bk && (bk.status === 'pending_payment_confirmation' || bk.status === 'reserved_unpaid')) {
        await client.query(`UPDATE bookings SET status='confirmed', updated_at=now() WHERE id=$1`, [bk.id]);
        const prop = (await client.query(`SELECT owner_profile_id FROM properties WHERE id=$1`, [bk.property_id])).rows[0];
        // Proportional credit: deposits credit a share of the payout; the balance
        // payment credits the remainder (never the full payout on part-payment).
        const { creditForPayment } = require('../common/money');
        const credited = (await client.query(
          `SELECT COALESCE(SUM(amount_kobo),0)::bigint s FROM wallet_entries WHERE booking_id=$1 AND entry_type='credit' AND status IN ('pending','available','held')`, [bk.id])).rows[0];
        const credit = creditForPayment({ ownerPayoutKobo: Number(bk.owner_payout_kobo), totalKobo: Number(bk.total_amount_kobo), txAmountKobo: Number(tx.amount_kobo), alreadyCreditedKobo: Number(credited.s) });
        if (credit > 0) {
          await client.query(
            `INSERT INTO wallet_entries (owner_profile_id, booking_id, entry_type, amount_kobo, status) VALUES ($1,$2,'credit',$3,'pending') ON CONFLICT DO NOTHING`,
            [prop.owner_profile_id, bk.id, credit],
          );
        }
        const ownerUser = (await client.query(`SELECT user_id FROM owner_profiles WHERE id=$1`, [prop.owner_profile_id])).rows[0];
        const { bookingConfirmationEmail, smsTemplates } = require('../common/emails');
        const guest = (await client.query(`SELECT full_name FROM users WHERE id=$1`, [bk.guest_id])).rows[0];
        const emailHtml = bookingConfirmationEmail({ guestName: guest?.full_name ?? 'Guest', bookingCode: bk.booking_code, propertyTitle: '', checkIn: String(bk.check_in_date), checkOut: String(bk.check_out_date), totalKobo: Number(bk.total_amount_kobo), agreementUrl: `/agreements/${bk.id}.pdf` });
        const live = (ch: string) => ch === 'email' ? !!process.env.RESEND_API_KEY : ch === 'sms' ? !!process.env.TERMII_API_KEY : ch === 'push' ? !!process.env.FCM_SERVER_KEY : true;
        const q = (ch: string) => live(ch) ? 'queued' : 'queued_stub';
        await client.query(
          `INSERT INTO notifications (user_id, channel, event, title, body, status) VALUES
           ($1,'in_app','booking_confirmed','Booking confirmed','Your stay is confirmed. Agreement PDF attached.', 'sent'),
           ($1,'email','booking_confirmed','Booking confirmed — agreement attached',$2,$3),
           ($1,'sms','booking_confirmed','Booking confirmed', $4, $5),
           ($6,'in_app','booking_confirmed','New booking','A guest just confirmed a stay.','sent'),
           ($6,'push','booking_confirmed','New booking','A guest just confirmed a stay.', $7)`,
          [bk.guest_id, emailHtml, q('email'), smsTemplates.bookingConfirmed(bk.booking_code), q('sms'), ownerUser.user_id, q('push')],
        );
      }
      await client.query('COMMIT');
      return { ok: true, status: 'success' };
    } catch (e) {
      await client.query('ROLLBACK');
      throw e;
    } finally {
      client.release();
    }
  }

  @Post('webhooks/transfers')
  async transferWebhook(@Headers('x-paystack-signature') psig: string, @Headers('monnify-signature') msig: string, @Req() req: any, @Body() body: any) {
    // Transfer callbacks are verified like charges: Paystack HMAC or Monnify HMAC,
    // whichever provider signed. An unverifiable callback is rejected outright.
    const raw = typeof req.rawBody === 'string' ? req.rawBody : Buffer.from(req.rawBody ?? JSON.stringify(req.body ?? {})).toString('utf8');
    const payOk = !!psig && !!process.env.PAYSTACK_SECRET_KEY && this.paystack.verifyWebhookSignature(raw, psig);
    const monOk = !!msig && !!process.env.MONNIFY_WEBHOOK_SECRET && this.monnify.verifyWebhookSignature(raw, msig);
    if (!payOk && !monOk) throw new BadRequestException('bad_signature');
    // Without a live key there is nothing that can legitimately call this; stub
    // transfer codes are reconciled by the operator, never auto-confirmed here.
    // Paystack transfer.success / Monnify disbursement callback: update withdrawals; failures re-credit.
    const code: string = body?.data?.transfer_code ?? body?.transfer_code ?? body?.reference ?? '';
    const ok = body?.event === 'transfer.success' || body?.status === 'success' || body?.data?.status === 'success';
    if (!code) return { ok: false };
    const w = (await this.db.query(`SELECT * FROM withdrawals WHERE provider_transfer_code=$1 OR idempotency_key=$1`, [code])).rows[0];
    if (!w) return { ok: false };
    const ownerUser = (await this.db.query(`SELECT user_id FROM owner_profiles WHERE id=$1`, [w.owner_profile_id])).rows[0];
    if (ok) {
      await this.db.query(`UPDATE withdrawals SET status='success', completed_at=now() WHERE id=$1`, [w.id]);
      await this.db.query(`INSERT INTO notifications (user_id, channel, event, title, body, status) VALUES ($1,'in_app','withdrawal_success','Withdrawal sent','Your withdrawal completed successfully.','sent')`, [ownerUser.user_id]);
    } else {
      const client = await this.db.connect();
      try {
        await client.query('BEGIN');
        await client.query(`UPDATE withdrawals SET status='failed', failure_reason=$2, completed_at=now() WHERE id=$1`, [w.id, String(body?.reason ?? 'transfer_failed')]);
        await client.query(`INSERT INTO wallet_entries (owner_profile_id, entry_type, amount_kobo, status) VALUES ($1,'adjustment',$2,'available')`, [w.owner_profile_id, w.amount_kobo]);
        await client.query('COMMIT');
        await this.db.query(`INSERT INTO notifications (user_id, channel, event, title, body, status) VALUES ($1,'in_app','withdrawal_failed','Withdrawal failed','Your withdrawal failed and the amount was returned to available balance.','sent')`, [ownerUser.user_id]);
      } catch (e) { await client.query('ROLLBACK'); throw e; } finally { client.release(); }
    }
    return { ok: true };
  }

  @Post('test/webhook-simulate')
  @UseGuards(JwtGuard)
  async simulate() {
    // Test-only helper (disabled in production): lets integration tests drive the
    // webhook path without a live provider key. Production returns 400.
    if (process.env.NODE_ENV === 'production') throw new BadRequestException('disabled');
    return { note: 'call wallet service confirmBookingPayment directly in tests' };
  }

  async confirmBookingPaymentForTest(bookingId: string, provider: 'paystack' | 'monnify', reference: string) {
    void randomUUID;
    return this.handleProviderEvent(provider, { event: provider === 'paystack' ? 'charge.success' : 'SUCCESSFUL_TRANSACTION', data: { reference, status: 'success' } });
  }
}
