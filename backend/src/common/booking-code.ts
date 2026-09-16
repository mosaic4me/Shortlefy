const CODE_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

export function generateBookingCode(): string {
  // Human-readable ref e.g. SHF-8F2K91. Prefix SHF fixed (was HVN in draft DDL comment).
  let s = '';
  for (let i = 0; i < 6; i++) s += CODE_ALPHABET[Math.floor(Math.random() * CODE_ALPHABET.length)];
  return `SHF-${s}`;
}

export function nightsBetween(checkIn: string, checkOut: string): number {
  const a = new Date(checkIn + 'T00:00:00Z').getTime();
  const b = new Date(checkOut + 'T00:00:00Z').getTime();
  const n = Math.round((b - a) / 86400000);
  if (!Number.isInteger(n) || n < 1) throw new Error('invalid_date_range');
  return n;
}
