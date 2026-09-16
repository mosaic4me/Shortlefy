import { Body, Controller, Get, Header, Inject, Post, Req, UseGuards, BadRequestException } from '@nestjs/common';
import { Pool } from 'pg';
import { randomUUID } from 'crypto';
import { PG_POOL } from '../database/database.module';
import { JwtGuard } from '../auth/jwt.guard';
import { PaystackService } from '../payments/paystack.service';
import { MonnifyService } from '../payments/monnify.service';

// Wallet §4.2 + §14.2/14.3: pending (booked, pre-T+24h) vs available (withdrawable).
// Balances pulled live, never stale cache (§8.2). Withdrawals are idempotent + row-locked.
@Controller('wallet')
@UseGuards(JwtGuard)
export class WalletController {
  constructor(@Inject(PG_POOL) private db: Pool, private paystack: PaystackService, private monnify: MonnifyService) {}

  private async ownerOf(userId: string) {
    const o = (await this.db.query(`SELECT * FROM owner_profiles WHERE user_id=$1`, [userId])).rows[0];
    if (!o) throw new BadRequestException('not_an_owner');
    return o;
  }

  @Get('balances')
  async balances(@Req() req: any) {
    const o = await this.ownerOf(req.user.sub);
    const { rows } = await this.db.query(
      `SELECT status, COALESCE(SUM(amount_kobo),0)::bigint AS sum FROM wallet_entries
       WHERE owner_profile_id=$1 AND status IN ('pending','available','held') GROUP BY status`, [o.id]);
    const get = (s: string) => Number(rows.find((r) => r.status === s)?.sum ?? 0);
    return { pending_kobo: get('pending'), available_kobo: get('available'), held_kobo: get('held') };
  }

  // Withdrawal history (status tracked pending → success/failed, §8.7).
  @Get('withdrawals')
  async withdrawals(@Req() req: any) {
    const o = await this.ownerOf(req.user.sub);
    return (await this.db.query(
      `SELECT w.*, b.bank_name, b.account_number FROM withdrawals w JOIN owner_bank_accounts b ON b.id=w.bank_account_id
       WHERE w.owner_profile_id=$1 ORDER BY w.created_at DESC LIMIT 100`, [o.id])).rows;
  }

  @Get('ledger')
  async ledger(@Req() req: any) {    const o = await this.ownerOf(req.user.sub);
    const { rows } = await this.db.query(`SELECT * FROM wallet_entries WHERE owner_profile_id=$1 ORDER BY created_at DESC LIMIT 200`, [o.id]);
    return rows;
  }

  // Payout forecast: pending credits with their release timestamps (owner plans cash flow).
  @Get('forecast')
  async forecast(@Req() req: any) {
    const o = await this.ownerOf(req.user.sub);
    return (await this.db.query(
      `SELECT we.amount_kobo, we.available_at, b.booking_code, b.check_in_date FROM wallet_entries we
       LEFT JOIN bookings b ON b.id=we.booking_id
       WHERE we.owner_profile_id=$1 AND we.status='pending' AND we.entry_type='credit' ORDER BY we.available_at`, [o.id])).rows;
  }

  // Revenue export (§8.5): per-booking CSV download of the ledger.
  @Get('export.csv')
  @Header('Content-Type', 'text/csv')
  async exportCsv(@Req() req: any) {
    const o = await this.ownerOf(req.user.sub);
    const { rows } = await this.db.query(
      `SELECT we.created_at, we.entry_type, we.amount_kobo, we.status, b.booking_code FROM wallet_entries we
       LEFT JOIN bookings b ON b.id=we.booking_id WHERE we.owner_profile_id=$1 ORDER BY we.created_at`, [o.id]);
    const lines = ['created_at,entry_type,amount_kobo,status,booking_code'];
    for (const r of rows) lines.push(`${r.created_at},${r.entry_type},${r.amount_kobo},${r.status},${r.booking_code ?? ''}`);
    return lines.join('\n');
  }

  @Post('withdraw')
  async withdraw(@Req() req: any, @Body() b: { amount_kobo: number; bank_account_id: string; provider?: 'paystack' | 'monnify'; idempotency_key?: string; pin?: string }) {
    const o = await this.ownerOf(req.user.sub);
    if (!Number.isInteger(b.amount_kobo) || b.amount_kobo <= 0) throw new BadRequestException('invalid_amount');
    // Server-side PIN check when the owner set one (bcrypt compare, never plaintext).
    const me = (await this.db.query(`SELECT withdrawal_pin_hash FROM users WHERE id=$1`, [req.user.sub])).rows[0];
    if (me?.withdrawal_pin_hash) {
      if (!b.pin) throw new BadRequestException('pin_required');
      const bcrypt = require('bcryptjs');
      if (!(await bcrypt.compare(b.pin, me.withdrawal_pin_hash))) throw new BadRequestException('pin_invalid');
    }
    const bank = (await this.db.query(`SELECT * FROM owner_bank_accounts WHERE id=$1 AND owner_profile_id=$2`, [b.bank_account_id, o.id])).rows[0];
    if (!bank || !bank.is_verified) throw new BadRequestException('bank_not_verified');
    const key = b.idempotency_key ?? randomUUID();
    const existing = (await this.db.query(`SELECT * FROM withdrawals WHERE idempotency_key=$1`, [key])).rows[0];
    if (existing) return existing; // retry-safe idempotency
    const client = await this.db.connect();
    try {
      await client.query('BEGIN');
      // Lock owner's available entries to prevent double-withdrawal.
      const fifo = (await client.query(
        `SELECT id, booking_id, amount_kobo FROM wallet_entries WHERE owner_profile_id=$1 AND status='available' ORDER BY created_at FOR UPDATE`, [o.id])).rows;
      const totalAvail = fifo.reduce((s: number, r: any) => s + Number(r.amount_kobo), 0);
      if (totalAvail < b.amount_kobo) throw new BadRequestException('insufficient_available_balance');
      // True FIFO debit: consume whole entries oldest-first; split the last one so
      // the remainder stays available (a partial withdrawal must never destroy it).
      let remaining = b.amount_kobo;
      for (const row of fifo) {
        if (remaining <= 0) break;
        const amt = Number(row.amount_kobo);
        if (amt <= remaining) {
          await client.query(`UPDATE wallet_entries SET status='withdrawn', updated_at=now() WHERE id=$1`, [row.id]);
          remaining -= amt;
        } else {
          await client.query(`UPDATE wallet_entries SET amount_kobo=$2, updated_at=now() WHERE id=$1`, [row.id, amt - remaining]);
          await client.query(
            `INSERT INTO wallet_entries (owner_profile_id, booking_id, entry_type, amount_kobo, status) VALUES ($1,$2,'withdrawal',$3,'withdrawn')`,
            [o.id, row.booking_id, remaining]);
          remaining = 0;
        }
      }
      let w;
      try {
        w = (await client.query(
          `INSERT INTO withdrawals (owner_profile_id, bank_account_id, amount_kobo, provider, idempotency_key, status) VALUES ($1,$2,$3,$4,$5,'pending') RETURNING *`,
          [o.id, bank.id, b.amount_kobo, b.provider ?? 'paystack', key])).rows[0];
      } catch (e: any) {
        // Idempotency-key race: a concurrent identical request won — return its row.
        if (String(e?.code) !== '23505') throw e;
        await client.query('ROLLBACK');
        return (await this.db.query(`SELECT * FROM withdrawals WHERE idempotency_key=$1`, [key])).rows[0];
      }
      await client.query('COMMIT');
      // Execute transfer outside tx (provider call). Stub when no live key — stays pending, operator runs transfer.
      const provider = (b.provider ?? 'paystack') as 'paystack' | 'monnify';
      let transferCode = `stub_${w.id}`;
      if (provider === 'paystack') {
        let recipient = bank.provider_recipient_code;
        if (!recipient) {
          recipient = (await this.paystack.createTransferRecipient(bank.bank_code, bank.account_number, bank.resolved_account_name)) ?? undefined as any;
          if (recipient) await this.db.query(`UPDATE owner_bank_accounts SET provider_recipient_code=$2 WHERE id=$1`, [bank.id, recipient]);
        }
        if (recipient) {
          const t = await this.paystack.initiateTransfer(b.amount_kobo, recipient, w.idempotency_key);
          transferCode = t.transfer_code;
          await this.db.query(`UPDATE withdrawals SET provider_transfer_code=$2 WHERE id=$1`, [w.id, transferCode]);
        } else {
          await this.db.query(`UPDATE withdrawals SET provider_transfer_code=$2 WHERE id=$1`, [w.id, transferCode]);
        }
      } else {
        // Monnify disbursement rail (§11.4 redundancy): same idempotency + tracking.
        const t = await this.monnify.initiateDisbursement({ amountKobo: b.amount_kobo, accountNumber: bank.account_number, bankCode: bank.bank_code, accountName: bank.resolved_account_name, reference: w.idempotency_key });
        transferCode = t.reference;
        await this.db.query(`UPDATE withdrawals SET provider_transfer_code=$2 WHERE id=$1`, [w.id, transferCode]);
      }
      return (await this.db.query(`SELECT * FROM withdrawals WHERE id=$1`, [w.id])).rows[0];
    } catch (e) {
      try { await client.query('ROLLBACK'); } catch { /* noop */ }
      throw e;
    } finally {
      client.release();
    }
  }
}
