// Cancellation policy templates per §8.6. Owner trust over guest convenience (§2.1):
// no-shows never refund regardless of tier.
export type CancellationPolicy = 'flexible' | 'moderate' | 'firm';

export function refundBasisPoints(policy: CancellationPolicy, opts: { isNoShow: boolean; msBeforeCheckIn: number }): number {
  if (opts.isNoShow) return 0;
  const H = 3600_000;
  switch (policy) {
    case 'flexible':
      return opts.msBeforeCheckIn >= 24 * H ? 10000 : 0;
    case 'moderate':
      if (opts.msBeforeCheckIn >= 5 * 24 * H) return 10000;
      if (opts.msBeforeCheckIn > 0) return 5000;
      return 0;
    case 'firm':
      if (opts.msBeforeCheckIn >= 14 * 24 * H) return 5000;
      return 0;
  }
}
