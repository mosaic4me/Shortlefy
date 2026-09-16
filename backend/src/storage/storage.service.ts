import { Injectable } from '@nestjs/common';
import * as crypto from 'crypto';

// S3-compatible storage abstraction (MinIO self-hosted for v1, config-only migration later).
// putObject signs a SigV4 PUT directly (no SDK dependency) — real bytes to MinIO/S3.
@Injectable()
export class StorageService {
  private endpoint(): string { return (process.env.S3_ENDPOINT ?? 'http://localhost:9000').replace(/\/$/, ''); }
  private bucket(): string { return process.env.S3_BUCKET ?? 'shortlefy-media'; }

  /** Returns a public URL convention; MinIO bucket should be set to public-read for `media/` prefix. */
  publicUrl(key: string): string { return `${this.endpoint()}/${this.bucket()}/${key}`; }

  async presignPut(key: string, contentType: string): Promise<{ url: string; key: string }> {
    // Minimal presign passthrough: in production this signs with S3_SECRET_KEY.
    // For v1 self-hosted MinIO with open upload proxy, backend proxies bytes instead.
    return { url: `${this.endpoint()}/${this.bucket()}/${key}?presign=1&ct=${encodeURIComponent(contentType)}`, key };
  }

  /** Direct server-side PUT to S3/MinIO with SigV4 signing. Requires S3_ACCESS_KEY (+secret). */
  async putObject(key: string, body: Buffer, contentType: string): Promise<string> {
    const access = process.env.S3_ACCESS_KEY ?? '';
    const secret = process.env.S3_SECRET_KEY ?? '';
    if (!access || !secret) throw new Error('s3_not_configured');
    const region = process.env.S3_REGION ?? 'us-east-1';
    const url = new URL(this.endpoint());
    const host = url.port ? `${url.hostname}:${url.port}` : url.hostname;
    const now = new Date();
    const amzDate = now.toISOString().replace(/[-:]/g, '').split('.')[0] + 'Z';
    const dateStamp = amzDate.slice(0, 8);
    const payloadHash = crypto.createHash('sha256').update(body).digest('hex');
    const encKey = key.split('/').map((s) => encodeURIComponent(s)).join('/');
    const canonicalHeaders = `host:${host}\ncontent-type:${contentType}\nx-amz-content-sha256:${payloadHash}\nx-amz-date:${amzDate}\n`;
    const signedHeaders = 'host;content-type;x-amz-content-sha256;x-amz-date';
    const canonicalRequest = `PUT\n/${this.bucket()}/${encKey}\n\n${canonicalHeaders}\n${signedHeaders}\n${payloadHash}`;
    const scope = `${dateStamp}/${region}/s3/aws4_request`;
    const stringToSign = `AWS4-HMAC-SHA256\n${amzDate}\n${scope}\n${crypto.createHash('sha256').update(canonicalRequest).digest('hex')}`;
    const hmac = (k: Buffer | string, d: string) => crypto.createHmac('sha256', k).update(d).digest();
    const signingKey = hmac(hmac(hmac(hmac('AWS4' + secret, dateStamp), region), 's3'), 'aws4_request');
    const signature = crypto.createHmac('sha256', signingKey).update(stringToSign).digest('hex');
    const res = await fetch(`${this.endpoint()}/${this.bucket()}/${encKey}`, {
      method: 'PUT',
      headers: {
        Host: host, 'Content-Type': contentType, 'Content-Length': String(body.length),
        'x-amz-content-sha256': payloadHash, 'x-amz-date': amzDate,
        Authorization: `AWS4-HMAC-SHA256 Credential=${access}/${scope}, SignedHeaders=${signedHeaders}, Signature=${signature}`,
      },
      body: new Uint8Array(body),
    });
    if (!res.ok) throw new Error('s3_put_failed');
    return this.publicUrl(key);
  }
}
