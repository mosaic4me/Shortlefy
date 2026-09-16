import { Injectable } from '@nestjs/common';
import * as crypto from 'crypto';

// Monnify secondary/redundancy rail. Same stub contract as Paystack (BUILD_LOG gate #2).
@Injectable()
export class MonnifyService {
  get configured(): boolean { return !!(process.env.MONNIFY_API_KEY && process.env.MONNIFY_SECRET_KEY); }

  async initializeTransaction(email: string, amountKobo: number, reference: string): Promise<{ checkout_url: string; reference: string; stub: boolean }> {
    if (!this.configured) return { checkout_url: `https://monnify.stub/checkout/${reference}`, reference, stub: true };
    // Monnify v2 init (basic-auth with apiKey:secretKey) — simplified; full reserved-account flow documented in code comment at call site.
    const basic = Buffer.from(`${process.env.MONNIFY_API_KEY}:${process.env.MONNIFY_SECRET_KEY}`).toString('base64');
    const auth = await fetch('https://api.monnify.com/api/v1/auth/login', { method: 'POST', headers: { Authorization: `Basic ${basic}` } });
    if (!auth.ok) throw new Error('monnify_auth_failed');
    const { responseBody }: any = await auth.json();
    const res = await fetch('https://api.monnify.com/api/v1/merchant/transactions/init-transaction', {
      method: 'POST', headers: { Authorization: `Bearer ${responseBody.accessToken}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ amount: amountKobo / 100, customerName: email, customerEmail: email, paymentReference: reference, paymentDescription: 'Shortlefy booking', contractCode: process.env.MONNIFY_CONTRACT_CODE, paymentMethods: ['CARD', 'ACCOUNT_TRANSFER'] }),
    });
    if (!res.ok) throw new Error('monnify_init_failed');
    const j: any = await res.json();
    return { checkout_url: j?.responseBody?.checkoutUrl ?? `https://monnify.stub/checkout/${reference}`, reference, stub: false };
  }

  verifyWebhookSignature(payload: string, signature: string): boolean {
    const secret = process.env.MONNIFY_WEBHOOK_SECRET ?? '';
    if (!secret) return false;
    const h = crypto.createHmac('sha512', secret).update(payload).digest('hex');
    return h === signature;
  }

  // Single disbursement to a verified Naira account (owner withdrawals).
  // Stub-gated on live keys (BUILD_LOG gate #2): without them returns a stub code
  // and the withdrawal stays pending for operator execution.
  async initiateDisbursement(opts: { amountKobo: number; accountNumber: string; bankCode: string; accountName: string; reference: string }): Promise<{ reference: string; stub: boolean }> {
    if (!this.configured) return { reference: `stub_monnify_${opts.reference}`, stub: true };
    const basic = Buffer.from(`${process.env.MONNIFY_API_KEY}:${process.env.MONNIFY_SECRET_KEY}`).toString('base64');
    const auth = await fetch('https://api.monnify.com/api/v1/auth/login', { method: 'POST', headers: { Authorization: `Basic ${basic}` } });
    if (!auth.ok) throw new Error('monnify_auth_failed');
    const { responseBody }: any = await auth.json();
    const res = await fetch('https://api.monnify.com/api/v1/disbursements/single', {
      method: 'POST', headers: { Authorization: `Bearer ${responseBody.accessToken}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ amount: opts.amountKobo / 100, reference: opts.reference, narration: 'Shortlefy owner payout', destinationBankCode: opts.bankCode, destinationAccountNumber: opts.accountNumber, destinationAccountName: opts.accountName, sourceAccountNumber: process.env.MONNIFY_SOURCE_ACCOUNT ?? '', contractCode: process.env.MONNIFY_CONTRACT_CODE }),
    });
    if (!res.ok) throw new Error('monnify_disburse_failed');
    return { reference: opts.reference, stub: false };
  }
}
