import { Injectable } from '@nestjs/common';
import * as crypto from 'crypto';

// ASSUMPTION (§2.6 restraint + §7.1): Termii selected first as concrete SMS route
// (cheapest verified Nigerian route at build time); Africa's Talking is a drop-in
// alternative behind this same interface. Requires live TERMII_API_KEY — without it,
// non-production logs OTP to console and marks stub; production throws.
export interface SmsSendResult { sent: boolean; stub: boolean; provider: string }

@Injectable()
export class SmsService {
  async sendOtp(phoneNumber: string, code: string): Promise<SmsSendResult> {
    const key = process.env.TERMII_API_KEY ?? '';
    if (!key) {
      if (process.env.NODE_ENV === 'production') throw new Error('sms_provider_not_configured');
      // eslint-disable-next-line no-console
      console.log(`[STUB sms/termii] OTP ${code} -> ${phoneNumber}`);
      return { sent: false, stub: true, provider: 'termii' };
    }
    const res = await fetch('https://api.ng.termii.com/api/sms/send', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ to: phoneNumber.replace('+', ''), from: 'Shortlefy', sms: `Your Shortlefy code is ${code}`, type: 'plain', channel: 'dnd', api_key: key }),
    });
    if (!res.ok) throw new Error('sms_send_failed');
    return { sent: true, stub: false, provider: 'termii' };
  }
}

export function hashOtp(code: string): string {
  return crypto.createHash('sha256').update(code).digest('hex');
}

export function randomOtp(): string {
  return String(Math.floor(100000 + Math.random() * 900000));
}
