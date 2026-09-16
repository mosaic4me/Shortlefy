import { Injectable } from '@nestjs/common';
import * as crypto from 'crypto';

// Paystack primary rail (§11.4, §14). Server-side init only — never client key exposure.
// Stub mode when PAYSTACK_SECRET_KEY empty (see BUILD_LOG gate #1); transfers queued not executed.
@Injectable()
export class PaystackService {
  get configured(): boolean { return !!process.env.PAYSTACK_SECRET_KEY; }

  async initializeTransaction(email: string, amountKobo: number, reference: string): Promise<{ authorization_url: string; reference: string; stub: boolean }> {
    if (!this.configured) return { authorization_url: `https://paystack.stub/checkout/${reference}`, reference, stub: true };
    const res = await fetch('https://api.paystack.co/transaction/initialize', {
      method: 'POST', headers: { Authorization: `Bearer ${process.env.PAYSTACK_SECRET_KEY}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ email, amount: amountKobo, reference }),
    });
    if (!res.ok) throw new Error('paystack_init_failed');
    const j: any = await res.json();
    return { authorization_url: j.data.authorization_url, reference: j.data.reference, stub: false };
  }

  verifyWebhookSignature(rawBody: string, signature: string): boolean {
    const secret = process.env.PAYSTACK_SECRET_KEY ?? '';
    if (!secret) return false;
    const h = crypto.createHmac('sha512', secret).update(rawBody).digest('hex');
    return h === signature;
  }

  async createTransferRecipient(bankCode: string, accountNumber: string, name: string): Promise<string | null> {
    if (!this.configured) return null;
    const res = await fetch('https://api.paystack.co/transferrecipient', {
      method: 'POST', headers: { Authorization: `Bearer ${process.env.PAYSTACK_SECRET_KEY}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ type: 'nuban', name, account_number: accountNumber, bank_code: bankCode, currency: 'NGN' }),
    });
    if (!res.ok) return null;
    const j: any = await res.json();
    return j?.data?.recipient_code ?? null;
  }

  // Guest refund against the original charge reference (dispute resolution).
  // Stub-gated on PAYSTACK_SECRET_KEY: without it returns stub and the ledger
  // reversal stands as the system of record until the operator refunds manually.
  async refundPayment(transactionReference: string, amountKobo?: number): Promise<{ ok: boolean; stub: boolean }> {
    if (!this.configured) return { ok: false, stub: true };
    const res = await fetch('https://api.paystack.co/refund', {
      method: 'POST', headers: { Authorization: `Bearer ${process.env.PAYSTACK_SECRET_KEY}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ transaction: transactionReference, ...(amountKobo ? { amount: amountKobo } : {}) }),
    });
    if (!res.ok) throw new Error('paystack_refund_failed');
    return { ok: true, stub: false };
  }

  async initiateTransfer(amountKobo: number, recipientCode: string, reference: string): Promise<{ transfer_code: string; stub: boolean }> {    if (!this.configured) return { transfer_code: `stub_transfer_${reference}`, stub: true };
    const res = await fetch('https://api.paystack.co/transfer', {
      method: 'POST', headers: { Authorization: `Bearer ${process.env.PAYSTACK_SECRET_KEY}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ source: 'balance', amount: amountKobo, recipient: recipientCode, reference }),
    });
    if (!res.ok) throw new Error('paystack_transfer_failed');
    const j: any = await res.json();
    return { transfer_code: j.data.transfer_code, stub: false };
  }
}
