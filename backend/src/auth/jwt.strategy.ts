import { Injectable } from '@nestjs/common';

// Reserved for optional passport wiring later; JwtGuard is the enforced guard.
// Kept as a documented placeholder so AuthModule has no passport runtime dependency.
@Injectable()
export class JwtStrategyShim {
  readonly note = 'JwtGuard (bearer verify) is authoritative; add passport-jwt only if needed.';
}
