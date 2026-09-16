import { formatNaira } from './money';

// Transactional message templates (§16). Pure HTML/SMS builders — the SEND paths
// (Resend/Termii/FCM) execute in the worker when live keys exist; these builders
// are the exact content queued, tested here without provider calls.
export function bookingConfirmationEmail(args: {
  guestName: string; bookingCode: string; propertyTitle: string;
  checkIn: string; checkOut: string; totalKobo: number; agreementUrl: string;
}): string {
  return `<!doctype html><html><body style="font-family:Georgia,serif;max-width:600px;margin:0 auto;color:#211F1C">` +
    `<h1 style="color:#8B6B33">Booking confirmed — ${args.bookingCode}</h1>` +
    `<p>Hi ${args.guestName}, your stay at <strong>${args.propertyTitle}</strong> is confirmed.</p>` +
    `<p>${args.checkIn} → ${args.checkOut} · Total ${formatNaira(args.totalKobo)} (NGN charged).</p>` +
    `<p>Your signed stay agreement is attached: <a href="${args.agreementUrl}">Stay Agreement (PDF)</a>.</p>` +
    `<p>Shortlefy · Lagos & Abuja</p></body></html>`;
}

export function payoutReceiptEmail(args: { ownerName: string; amountKobo: number; reference: string }): string {
  return `<!doctype html><html><body style="font-family:Georgia,serif;color:#211F1C">` +
    `<h1 style="color:#8B6B33">Withdrawal ${args.reference}</h1>` +
    `<p>Hi ${args.ownerName}, ${formatNaira(args.amountKobo)} is on its way to your verified bank account.</p></body></html>`;
}

export function balanceDueEmail(args: { guestName: string; amountKobo: number; dueAt: string }): string {
  return `<p>Hi ${args.guestName}, your remaining balance of ${formatNaira(args.amountKobo)} auto-charges before ${args.dueAt}. Keep your payment method funded.</p>`;
}

/** SMS alerts must fit one 160-char segment (Termii/DND pricing is per segment). */
export function smsAlert(text: string): string {
  const t = text.replace(/\s+/g, ' ').trim();
  return t.length <= 160 ? t : t.slice(0, 157) + '...';
}

export const smsTemplates = {
  bookingConfirmed: (code: string) => smsAlert(`Shortlefy: booking ${code} confirmed. Agreement PDF in your Trips.`),
  payoutReleased: () => smsAlert(`Shortlefy: part of your pending balance is now available. Open Wallet to withdraw.`),
  requestExpiring: (mins: number) => smsAlert(`Shortlefy: your hold expires in ${mins} min. Complete payment now.`),
};
