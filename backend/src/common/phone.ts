// Canonical Nigerian phone form shared by signup, OTP request/verify, login and
// team-invite lookup. Users re-type numbers between request and verify
// (+234… vs 080… vs spaces) — without this the verify 401s against a live
// challenge for the same SIM. Canonical form: digits only, 0-leading local.
export function normPhone(raw: unknown): string {
  let s = String(raw ?? '').replace(/[\s\-.()]/g, '');
  if (s.startsWith('+234')) s = '0' + s.slice(4);
  else if (s.startsWith('234') && s.length > 10) s = '0' + s.slice(3);
  return s;
}
