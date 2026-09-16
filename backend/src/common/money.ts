export const KOBO_PER_NAIRA = 100;

/** All money is integer kobo. Never float. Throws on non-integer. */
export function toKobo(naira: number): number {
  const kobo = Math.round(naira * KOBO_PER_NAIRA);
  if (!Number.isSafeInteger(kobo) || kobo < 0) throw new Error('invalid_money');
  return kobo;
}

export function formatNaira(kobo: number): string {
  if (!Number.isInteger(kobo)) throw new Error('money_must_be_integer_kobo');
  return `₦${(kobo / KOBO_PER_NAIRA).toLocaleString('en-NG', { minimumFractionDigits: 2, maximumFractionDigits: 2 })}`;
}

/** Booking total = nightly*nights + cleaning + service fee. Commission computed separately. */
export function computeBookingTotals(args: {
  nightlyRateKobo: number;
  nights: number;
  cleaningFeeKobo?: number;
  serviceFeePct?: number; // default 5
  commissionPct?: number; // default 12
}): { subtotal: number; serviceFee: number; total: number; commission: number; ownerPayout: number } {
  const cleaning = args.cleaningFeeKobo ?? 0;
  const servicePct = args.serviceFeePct ?? 5;
  const commissionPct = args.commissionPct ?? 12;
  for (const v of [args.nightlyRateKobo, args.nights, cleaning]) {
    if (!Number.isInteger(v) || v < 0) throw new Error('invalid_money_input');
  }
  const subtotal = args.nightlyRateKobo * args.nights + cleaning;
  // Integer-basis-point math to avoid float drift.
  const serviceFee = Math.round((subtotal * servicePct * 100) / 10000);
  const total = subtotal + serviceFee;
  const commission = Math.round((subtotal * commissionPct * 100) / 10000);
  const ownerPayout = total - serviceFee - commission;
  if (ownerPayout < 0) throw new Error('negative_payout');
  return { subtotal, serviceFee, total, commission, ownerPayout };
}
