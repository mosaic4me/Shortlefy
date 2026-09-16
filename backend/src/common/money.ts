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

/** Wallet credit for a single successful payment (§4.2/§14.1): full bookings credit
 *  the whole payout; deposit bookings credit proportionally to the amount received
 *  (never the full payout on a part-payment), balance payments credit the remainder. */
export function creditForPayment(args: { ownerPayoutKobo: number; totalKobo: number; txAmountKobo: number; alreadyCreditedKobo?: number }): number {
  const { ownerPayoutKobo, totalKobo, txAmountKobo, alreadyCreditedKobo = 0 } = args;
  if (![ownerPayoutKobo, totalKobo, txAmountKobo, alreadyCreditedKobo].every((v) => Number.isInteger(v) && v >= 0)) throw new Error('invalid_money_input');
  if (totalKobo <= 0) throw new Error('invalid_money_input');
  const share = Math.round((ownerPayoutKobo * txAmountKobo) / totalKobo);
  return Math.max(0, Math.min(share, ownerPayoutKobo - alreadyCreditedKobo));
}
export function computeDeposit(totalKobo: number, depositPct: number): { deposit: number; balance: number } {
  if (!Number.isInteger(totalKobo) || totalKobo <= 0) throw new Error('invalid_money_input');
  if (!Number.isInteger(depositPct) || depositPct < 20 || depositPct > 50) throw new Error('deposit_20_50');
  const deposit = Math.round((totalKobo * depositPct) / 100);
  return { deposit, balance: totalKobo - deposit };
}

/** Long-stay split (§4.3): 28+ night stays release in 28-day increments from
 *  check-in (Airbnb monthly-release precedent), not one lump sum. Returns the
 *  payout per chunk in order; chunks sum exactly to the total (remainder last). */
export function splitLongStayPayout(ownerPayoutKobo: number, nights: number, chunkNights = 28): number[] {
  if (!Number.isInteger(ownerPayoutKobo) || ownerPayoutKobo < 0) throw new Error('invalid_money_input');
  if (!Number.isInteger(nights) || nights < 1) throw new Error('invalid_nights');
  if (nights < 28) return [ownerPayoutKobo];
  const chunks: number[] = [];
  let remainingNights = nights;
  let remaining = ownerPayoutKobo;
  while (remainingNights > 0) {
    const take = Math.min(chunkNights, remainingNights);
    const amt = take === remainingNights ? remaining : Math.floor((ownerPayoutKobo * take) / nights);
    chunks.push(amt);
    remaining -= amt;
    remainingNights -= take;
  }
  return chunks;
}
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
