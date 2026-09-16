import { Inject, Injectable, Logger } from '@nestjs/common';
import { Pool } from 'pg';
import { PG_POOL } from '../database/database.module';

// Scheduled jobs — literal §14.2 + §4.5 + §14.4 implementations. Registered as BullMQ
// repeatables in JobsModule; these methods are the job bodies (also callable from tests).
@Injectable()
export class ScheduledJobs {
  private log = new Logger('jobs');
  constructor(@Inject(PG_POOL) private db: Pool) {}

  /** release_pending_payouts every 15 min (§14.2): pending -> available when the
   *  entry's own available_at passes (24h post-check-in for chunk 1, +28d per
   *  further long-stay chunk) AND checked_in recorded AND no open dispute. */
  async releasePendingPayouts(): Promise<number> {
    const { rows } = await this.db.query(
      `UPDATE wallet_entries we SET status='available', updated_at=now()
       FROM bookings b
       WHERE we.booking_id=b.id AND we.status='pending' AND we.entry_type='credit'
         AND we.available_at IS NOT NULL AND we.available_at <= now()
         AND b.checked_in_at IS NOT NULL
         AND NOT EXISTS (SELECT 1 FROM disputes d WHERE d.booking_id=b.id AND d.status IN ('open','under_review'))
       RETURNING we.id`);
    // Notify owners whose balance just became available (§16).
    for (const r of rows) {
      const o = (await this.db.query(
        `SELECT op.user_id FROM wallet_entries we JOIN owner_profiles op ON op.id=we.owner_profile_id WHERE we.id=$1`, [r.id])).rows[0];
      if (o) await this.db.query(`INSERT INTO notifications (user_id, channel, event, title, body, status) VALUES ($1,'in_app','payout_released','Payout available','Part of your pending balance is now withdrawable.','sent')`, [o.user_id]);
    }
    if (rows.length) this.log.log(`released ${rows.length} payouts`);
    return rows.length;
  }

  /** Reservation-hold expiry every 1 min: reserved_unpaid past window -> expired (dates free via constraint). */
  async expireReservations(): Promise<number> {
    const { rows } = await this.db.query(
      `UPDATE bookings SET status='expired', updated_at=now()
       WHERE status='reserved_unpaid' AND reservation_expires_at IS NOT NULL AND reservation_expires_at <= now()
       RETURNING id, guest_id`);
    for (const r of rows) {
      await this.db.query(`INSERT INTO notifications (user_id, channel, event, title, body, status) VALUES ($1,'in_app','request_expired','Hold expired','Your unpaid hold expired and the dates were released.','sent')`, [r.guest_id]);
    }
    return rows.length;
  }

  /** Completion sweep: checked-in stays past checkout date become completed (review-eligible, analytics-counted). */
  async sweepCompletions(): Promise<number> {
    const { rows } = await this.db.query(
      `UPDATE bookings SET status='completed', updated_at=now()
       WHERE status='checked_in' AND check_out_date < CURRENT_DATE RETURNING id`);
    return rows.length;
  }
  /** No-show sweep: confirmed but never checked in 48h past check-in -> system dispute (§4.3). */
  async raiseNoShowDisputes(): Promise<number> {
    const { rows } = await this.db.query(
      `INSERT INTO disputes (booking_id, raised_by, category, description)
       SELECT b.id, 'system', 'no_check_in', 'No check-in recorded 48h past scheduled check-in; resolve per cancellation policy.'
       FROM bookings b WHERE b.status='confirmed' AND b.checked_in_at IS NULL
         AND b.check_in_date + interval '48 hours' < now()
         AND NOT EXISTS (SELECT 1 FROM disputes d WHERE d.booking_id=b.id)
       RETURNING id, booking_id`);
    for (const r of rows) {
      const bk = (await this.db.query(
        `SELECT b.guest_id, op.user_id AS owner_user_id FROM bookings b JOIN properties p ON p.id=b.property_id
         JOIN owner_profiles op ON op.id=p.owner_profile_id WHERE b.id=$1`, [r.booking_id])).rows[0];
      if (bk) {
        await this.db.query(
          `INSERT INTO notifications (user_id, channel, event, title, body, status) VALUES
           ($1,'in_app','dispute_opened','No-show review','No check-in was recorded; admin will resolve per policy.','sent'),
           ($2,'in_app','dispute_opened','No-show review','No check-in was recorded; admin will resolve per policy.','sent')`,
          [bk.guest_id, bk.owner_user_id]);
      }
    }
    return rows.length;
  }

  /** Deposit balance sweep (§4.4): deposit-mode bookings past balance_due_at with
   *  no successful balance transaction auto-cancel per the cancellation policy
   *  and release the slot. Live provider auto-charge (tokenized auth) executes
   *  here when keys are configured — until then this sweep only cancels. */
  async sweepDueBalances(): Promise<number> {
    const due = (await this.db.query(
      `SELECT b.* FROM bookings b WHERE b.payment_mode='deposit' AND b.status='confirmed'
        AND b.balance_due_at IS NOT NULL AND b.balance_due_at <= now()
        AND NOT EXISTS (SELECT 1 FROM payment_transactions t WHERE t.booking_id=b.id AND t.transaction_type='booking_balance' AND t.status='success')`)).rows;
    let n = 0;
    for (const b of due) {
      // No live charge path without provider keys: cancel + reverse ledger.
      await this.db.query(`UPDATE bookings SET status='cancelled_by_guest', updated_at=now() WHERE id=$1`, [b.id]);
      await this.db.query(`UPDATE wallet_entries SET status='reversed', updated_at=now() WHERE booking_id=$1 AND status IN ('pending','held')`, [b.id]);
      await this.db.query(`INSERT INTO notifications (user_id, channel, event, title, body, status) VALUES ($1,'in_app','booking_cancelled','Balance unpaid','Your remaining balance failed and the booking auto-cancelled per policy.','sent')`, [b.guest_id]);
      n++;
    }
    if (n) this.log.log(`balance sweep cancelled ${n} unpaid-balance bookings`);
    return n;
  }

  /** Dispatch queued email/sms/push rows (§16 fan-out). Sends only when the live
   *  key for that channel exists; otherwise rows stay queued_stub for the operator.
   *  Recipient address/device resolves from the users table + registered tokens. */
  async dispatchQueued(): Promise<number> {
    const rows = (await this.db.query(
      `SELECT n.*, u.email, u.phone_number FROM notifications n JOIN users u ON u.id=n.user_id
       WHERE n.status='queued' AND n.channel IN ('email','sms','push') ORDER BY n.created_at LIMIT 100`)).rows;
    let n = 0;
    for (const r of rows) {
      try {
        if (r.channel === 'email' && process.env.RESEND_API_KEY && r.email) {
          const res = await fetch('https://api.resend.com/emails', {
            method: 'POST', headers: { Authorization: `Bearer ${process.env.RESEND_API_KEY}`, 'Content-Type': 'application/json' },
            body: JSON.stringify({ from: 'Shortlefy <noreply@shortlefy.ng>', to: r.email, subject: r.title, html: r.body }),
          });
          if (!res.ok) throw new Error('resend_failed');
        } else if (r.channel === 'sms' && process.env.TERMII_API_KEY && r.phone_number) {
          const res = await fetch('https://api.ng.termii.com/api/sms/send', {
            method: 'POST', headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ to: r.phone_number.replace('+', ''), from: 'Shortlefy', sms: String(r.body).slice(0, 160), type: 'plain', channel: 'dnd', api_key: process.env.TERMII_API_KEY }),
          });
          if (!res.ok) throw new Error('termii_failed');
        } else if (r.channel === 'push' && process.env.FCM_SERVER_KEY) {
          const tok = (await this.db.query(
            `SELECT data FROM notifications WHERE user_id=$1 AND event='device_registered' ORDER BY created_at DESC LIMIT 1`, [r.user_id])).rows[0];
          const token = tok?.data?.token;
          if (!token) throw new Error('no_device_token');
          const res = await fetch('https://fcm.googleapis.com/fcm/send', {
            method: 'POST', headers: { Authorization: `key=${process.env.FCM_SERVER_KEY}`, 'Content-Type': 'application/json' },
            body: JSON.stringify({ to: token, notification: { title: r.title, body: String(r.body).slice(0, 200) } }),
          });
          if (!res.ok) throw new Error('fcm_failed');
        } else {
          continue; // no key or no recipient — stays queued for a later pass
        }
        await this.db.query(`UPDATE notifications SET status='sent' WHERE id=$1`, [r.id]);
        n++;
      } catch {
        await this.db.query(`UPDATE notifications SET status='failed' WHERE id=$1`, [r.id]);
      }
    }
    return n;
  }

  /** Reconciliation auto-heal (§14.4): for stuck bookings with initiated Paystack
   *  transactions, verify server-side with the provider; on success, confirm the
   *  booking exactly like the webhook path. Key-gated: without PAYSTACK_SECRET_KEY
   *  this only reports (reconciliationReport). */
  async healStuckBookings(): Promise<number> {
    if (!process.env.PAYSTACK_SECRET_KEY) return 0;
    const stuck = (await this.db.query(
      `SELECT b.*, t.provider_reference FROM bookings b JOIN payment_transactions t ON t.booking_id=b.id
       WHERE b.status='pending_payment_confirmation' AND t.provider='paystack' AND t.status='initiated' AND b.created_at < now() - interval '30 minutes'`)).rows;
    let n = 0;
    for (const b of stuck) {
      try {
        const res = await fetch(`https://api.paystack.co/transaction/verify/${b.provider_reference}`, {
          headers: { Authorization: `Bearer ${process.env.PAYSTACK_SECRET_KEY}` },
        });
        if (!res.ok) continue;
        const j: any = await res.json();
        if (j?.data?.status !== 'success') continue;
        const client = await this.db.connect();
        try {
          await client.query('BEGIN');
          await client.query(`UPDATE payment_transactions SET status='success', webhook_received_at=now() WHERE provider='paystack' AND provider_reference=$1`, [b.provider_reference]);
          await client.query(`UPDATE bookings SET status='confirmed', updated_at=now() WHERE id=$1`, [b.id]);
          const prop = (await client.query(`SELECT owner_profile_id FROM properties WHERE id=$1`, [b.property_id])).rows[0];
          const { creditForPayment } = require('../common/money');
          const credited = (await client.query(`SELECT COALESCE(SUM(amount_kobo),0)::bigint s FROM wallet_entries WHERE booking_id=$1 AND entry_type='credit' AND status IN ('pending','available','held')`, [b.id])).rows[0];
          const tx = (await client.query(`SELECT amount_kobo FROM payment_transactions WHERE provider='paystack' AND provider_reference=$1`, [b.provider_reference])).rows[0];
          const credit = creditForPayment({ ownerPayoutKobo: Number(b.owner_payout_kobo), totalKobo: Number(b.total_amount_kobo), txAmountKobo: Number(tx.amount_kobo), alreadyCreditedKobo: Number(credited.s) });
          if (credit > 0) await client.query(`INSERT INTO wallet_entries (owner_profile_id, booking_id, entry_type, amount_kobo, status) VALUES ($1,$2,'credit',$3,'pending') ON CONFLICT DO NOTHING`, [prop.owner_profile_id, b.id, credit]);
          await client.query('COMMIT');
          n++;
        } catch { await client.query('ROLLBACK'); } finally { client.release(); }
      } catch { /* network failure — next pass */ }
    }
    return n;
  }

  /** Daily reconciliation (§14.4): flag bookings stuck in pending_payment_confirmation. */
  async reconciliationReport(): Promise<any[]> {
    const { rows } = await this.db.query(
      `SELECT b.id, b.booking_code, b.status, b.created_at FROM bookings b
       WHERE b.status='pending_payment_confirmation' AND b.created_at < now() - interval '30 minutes'`);
    return rows;
  }

  // ---- Notification sweeps (§16 matrix). All dedupe via the notifications table
  // (data JSONB carries booking_id + window) so repeats are safe. Channels fan out
  // to push/email/sms in the worker when live keys exist; in_app rows always land.

  /** Request-to-book expiring within 30 min: nudge unpaid guest + unresponded owner. */
  async sweepExpiringSoon(): Promise<number> {
    const rows = (await this.db.query(
      `SELECT b.*, p.owner_profile_id FROM bookings b JOIN properties p ON p.id=b.property_id
       WHERE b.status='reserved_unpaid' AND b.reservation_expires_at BETWEEN now() AND now() + interval '30 minutes'`)).rows;
    let n = 0;
    for (const b of rows) {
      const dup = (await this.db.query(
        `SELECT 1 FROM notifications WHERE event='request_expiring' AND data->>'booking_id'=$1 LIMIT 1`, [b.id])).rows[0];
      if (dup) continue;
      const ownerUser = (await this.db.query(`SELECT user_id FROM owner_profiles WHERE id=$1`, [b.owner_profile_id])).rows[0];
      await this.db.query(
        `INSERT INTO notifications (user_id, channel, event, title, body, data, status) VALUES
         ($1,'in_app','request_expiring','Request expiring soon','Your hold expires within 30 minutes — complete payment now.', $3,'sent'),
         ($2,'in_app','request_expiring','Request expiring soon','A booking request on your property expires within 30 minutes.', $3,'sent')`,
        [b.guest_id, ownerUser.user_id, JSON.stringify({ booking_id: b.id })]);
      n++;
    }
    return n;
  }

  /** Check-in day: guest gets address + house rules pointer; owner gets mark-arrived shortcut. */
  async sweepCheckinDay(): Promise<number> {
    const rows = (await this.db.query(
      `SELECT b.*, p.owner_profile_id, p.address_line FROM bookings b JOIN properties p ON p.id=b.property_id
       WHERE b.status='confirmed' AND b.check_in_date = CURRENT_DATE`)).rows;
    let n = 0;
    for (const b of rows) {
      const dup = (await this.db.query(
        `SELECT 1 FROM notifications WHERE event='checkin_day' AND data->>'booking_id'=$1 LIMIT 1`, [b.id])).rows[0];
      if (dup) continue;
      const ownerUser = (await this.db.query(`SELECT user_id FROM owner_profiles WHERE id=$1`, [b.owner_profile_id])).rows[0];
      await this.db.query(
        `INSERT INTO notifications (user_id, channel, event, title, body, data, status) VALUES
         ($1,'in_app','checkin_day','Check-in today','Today is check-in day. Address: ${b.address_line}. Tap "I\'ve arrived" on arrival.', $3,'sent'),
         ($2,'in_app','checkin_day','Guest arrives today','A guest checks in today — use "mark guest as arrived" once they are in.', $3,'sent')`,
        [b.guest_id, ownerUser.user_id, JSON.stringify({ booking_id: b.id })]);
      n++;
    }
    return n;
  }

  /** Deposit balance due: 3-day and 1-day windows before balance_due_at (§16). */
  async sweepBalanceReminders(): Promise<number> {
    const rows = (await this.db.query(
      `SELECT * FROM bookings WHERE payment_mode='deposit' AND status='confirmed' AND balance_due_at IS NOT NULL AND balance_due_at <= now() + interval '3 days'
        AND NOT EXISTS (SELECT 1 FROM payment_transactions t WHERE t.booking_id=bookings.id AND t.transaction_type='booking_balance' AND t.status='success')`)).rows;
    let n = 0;
    for (const b of rows) {
      const hoursLeft = (new Date(b.balance_due_at).getTime() - Date.now()) / 3600000;
      const window = hoursLeft <= 24 ? '1day' : '3day';
      const dup = (await this.db.query(
        `SELECT 1 FROM notifications WHERE event='balance_due' AND data->>'booking_id'=$1 AND data->>'window'=$2 LIMIT 1`, [b.id, window])).rows[0];
      if (dup) continue;
      await this.db.query(
        `INSERT INTO notifications (user_id, channel, event, title, body, data, status) VALUES
         ($1,'in_app','balance_due','Balance payment due','Your remaining balance auto-charges soon. Keep your payment method funded.', $2,'sent')`,
        [b.guest_id, JSON.stringify({ booking_id: b.id, window })]);
      n++;
    }
    return n;
  }

  /** Review nudge: checked-in >24h ago, no review yet, no prior nudge (soft banner fuel). */  async sweepReviewNudges(): Promise<number> {
    const rows = (await this.db.query(
      `SELECT b.* FROM bookings b WHERE b.status='checked_in' AND b.checked_in_at < now() - interval '24 hours'
        AND NOT EXISTS (SELECT 1 FROM reviews r WHERE r.booking_id=b.id)`)).rows;
    let n = 0;
    for (const b of rows) {
      const dup = (await this.db.query(
        `SELECT 1 FROM notifications WHERE event='review_nudge' AND data->>'booking_id'=$1 LIMIT 1`, [b.id])).rows[0];
      if (dup) continue;
      await this.db.query(
        `INSERT INTO notifications (user_id, channel, event, title, body, data, status) VALUES
         ($1,'in_app','review_nudge','How was your stay?','Leave a verified-stay review when ready.', $2,'sent')`,
        [b.guest_id, JSON.stringify({ booking_id: b.id })]);
      n++;
    }
    return n;
  }
}
