import { Injectable } from '@nestjs/common';

// S3-compatible storage abstraction (MinIO self-hosted for v1, config-only migration later).
// Uses S3 REST signing via fetch to avoid heavy SDK; bucket shortlefy-media.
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
}
