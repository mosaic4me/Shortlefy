import { Body, Controller, Inject, Post, Req, UseGuards, BadRequestException } from '@nestjs/common';
import { Pool } from 'pg';
import { PG_POOL } from '../database/database.module';
import { JwtGuard } from '../auth/jwt.guard';
import { YouverifyProvider } from './identity.provider';

@Controller('identity')
@UseGuards(JwtGuard)
export class IdentityController {
  constructor(@Inject(PG_POOL) private db: Pool, private kyc: YouverifyProvider) {}

  // Guests must verify before FIRST payment (§7.1); owners before approval (§8.1).
  @Post('verify')
  async verify(@Req() req: any, @Body() body: { type: 'nin' | 'bvn'; value: string }) {
    const userId = req.user.sub;
    if (!body?.value) throw new BadRequestException('value_required');
    const r = body.type === 'nin' ? await this.kyc.verifyNin(body.value) : await this.kyc.verifyBvn(body.value);
    await this.db.query(
      `UPDATE users SET identity_status=$2, identity_provider=$3, identity_reference=$4, updated_at=now() WHERE id=$1`,
      [userId, r.verified ? 'verified' : 'pending', r.provider, r.reference],
    );
    return { verified: r.verified, provider: r.provider, note: r.verified ? undefined : 'kyc_pending_manual_review_or_stub_key' };
  }
}
