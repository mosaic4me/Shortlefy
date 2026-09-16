import { Injectable } from '@nestjs/common';

// Identity verification abstraction (§7.1). Concrete default: Youverify.
// Swappable to Smile Identity / Prembly without caller changes.
export interface KycResult { verified: boolean; reference: string; provider: string; }
export interface IdentityVerificationProvider {
  name: string;
  verifyNin(nin: string, opts?: any): Promise<KycResult>;
  verifyBvn(bvn: string, opts?: any): Promise<KycResult>;
}

@Injectable()
export class YouverifyProvider implements IdentityVerificationProvider {
  name = 'youverify';
  async verifyNin(nin: string): Promise<KycResult> {
    const key = process.env.YOUVERIFY_API_KEY ?? '';
    if (!key) return { verified: false, reference: `stub_nin_${nin.slice(-4)}`, provider: 'youverify' };
    const res = await fetch('https://api.youverify.co/v2/api/identity/ng/nin', {
      method: 'POST', headers: { 'Content-Type': 'application/json', token: key }, body: JSON.stringify({ id: nin, isSubjectConsent: true }),
    });
    if (!res.ok) throw new Error('kyc_lookup_failed');
    const j: any = await res.json();
    return { verified: j?.status === true || j?.success === true, reference: String(j?.id ?? nin), provider: 'youverify' };
  }
  async verifyBvn(bvn: string): Promise<KycResult> {
    const key = process.env.YOUVERIFY_API_KEY ?? '';
    if (!key) return { verified: false, reference: `stub_bvn_${bvn.slice(-4)}`, provider: 'youverify' };
    const res = await fetch('https://api.youverify.co/v2/api/identity/ng/bvn', {
      method: 'POST', headers: { 'Content-Type': 'application/json', token: key }, body: JSON.stringify({ id: bvn, isSubjectConsent: true }),
    });
    if (!res.ok) throw new Error('kyc_lookup_failed');
    const j: any = await res.json();
    return { verified: j?.status === true || j?.success === true, reference: String(j?.id ?? bvn), provider: 'youverify' };
  }
}
