import { Inject, Injectable, Logger } from '@nestjs/common';
import { Pool } from 'pg';
import { PG_POOL } from '../database/database.module';

// Scheduled jobs — literal §14.2 + §4.5 + §14.4 implementations. Registered as BullMQ
// repeatables in JobsModule; these methods are the job bodies (also callable from tests).
@Injectable()
export class ScheduledJobs {
  private log = new Logger('jobs');
  constructor(@Inject(PG_POOL) private db: Pool) {}

  /** release_pending_payouts every 15 min: pending -> available at checked_in+24h iff no open dispute. */
  async releasePendingPayouts(): Promise<number> {
    const { rows } = await this.db.query(
      `UPDATE wallet_entries we SET status='available', available_at=now(), updated_at=now()
       FROM bookings b
       WHERE we.booking_id=b.id AND we.status='pending' AND we.entry_type='credit'
         AND b.checked_in_at IS NOT NULL AND b.checked_in_at + interval '24 hours' <= now()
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
       RETURNING id`);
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
       RETURNING id`);
    return rows.length;
  }

  /** Daily reconciliation (§14.4): flag bookings stuck in pending_payment_confirmation. */
  async reconciliationReport(): Promise<any[]> {
    const { rows } = await this.db.query(
      `SELECT b.id, b.booking_code, b.status, b.created_at FROM bookings b
       WHERE b.status='pending_payment_confirmation' AND b.created_at < now() - interval '30 minutes'`);
    return rows;
  }
}
