import { Injectable, Inject } from '@nestjs/common';
import { Queue } from 'bullmq';
import IORedis from 'ioredis';

export const QUEUES = { media: 'media-compress', payouts: 'payouts', reservations: 'reservations', reconcile: 'reconcile' } as const;

let connection: IORedis | null = null;
export function redisConnection(): IORedis {
  // enableOfflineQueue:false → commands fail fast when Redis is down instead of
  // hanging callers forever (media upload, schedules). Reconnects in background.
  if (!connection) connection = new IORedis(process.env.REDIS_URL ?? 'redis://localhost:6379', { maxRetriesPerRequest: null, enableOfflineQueue: false, connectTimeout: 5000 });
  return connection;
}

@Injectable()
export class QueuesService {
  readonly media = new Queue(QUEUES.media, { connection: redisConnection() });
  readonly payouts = new Queue(QUEUES.payouts, { connection: redisConnection() });
  readonly reservations = new Queue(QUEUES.reservations, { connection: redisConnection() });
  readonly reconcile = new Queue(QUEUES.reconcile, { connection: redisConnection() });

  async enqueueMediaCompress(propertyId: string, mediaId: string) {
    // Rate-limited compression: lightweight warm-grade normalization (brightness/contrast/WB),
    // NOT AI generation (§9.3). Video capped 60s server-side.
    await this.media.add('compress', { propertyId, mediaId }, { attempts: 3, backoff: { type: 'exponential', delay: 5000 } });
  }
}
