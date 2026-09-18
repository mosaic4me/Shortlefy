import { Module, OnModuleInit, Inject } from '@nestjs/common';
import { Queue, Worker } from 'bullmq';
import { QUEUES, redisConnection } from './queues.service';
import { QueuesService } from './queues.service';
import { ScheduledJobs } from './scheduled.jobs';
import { Pool } from 'pg';
import { PG_POOL } from '../database/database.module';

@Module({ providers: [QueuesService, ScheduledJobs], exports: [QueuesService, ScheduledJobs] })
export class JobsModule implements OnModuleInit {
  constructor(@Inject(PG_POOL) private db: Pool, private jobs: ScheduledJobs) {}
  async onModuleInit() {
    // Resilience: the API must boot and serve even if Redis is down (jobs simply
    // don't schedule until Redis returns — never a boot crash in prod or dev).
    // NOTE: ioredis retries forever by default, so the ping is raced against a
    // timeout — otherwise boot hangs indefinitely with no Redis.
    let conn: any = null;
    try {
      conn = redisConnection();
      await Promise.race([
        conn.ping(),
        new Promise((_, reject) => setTimeout(() => reject(new Error('redis_ping_timeout')), 5000)),
      ]);
    } catch (e) {
      // eslint-disable-next-line no-console
      console.warn(`[jobs] Redis unavailable at boot (${process.env.REDIS_URL}) — schedules disabled, API still serving.`);
      try { conn?.disconnect(); } catch { /* noop */ }
      return;
    }
    // Repeatable schedules (BullMQ). In-process workers keep VPS footprint light (§11.3).
    for (const [name, pattern] of [['payout-release', '*/15 * * * *'], ['reservation-expiry', '* * * * *'], ['balance-dues', '*/30 * * * *'], ['reminders', '*/10 * * * *'], ['noshow-sweep', '*/30 * * * *']] as const) {
      const q = new Queue(name, { connection: conn });
      await q.add(name, {}, { repeat: { pattern }, removeOnComplete: 100, removeOnFail: 100 });
      new Worker(name, async () => {
        if (name === 'payout-release') await this.jobs.releasePendingPayouts();
        if (name === 'reservation-expiry') await this.jobs.expireReservations();
        if (name === 'balance-dues') await this.jobs.sweepDueBalances();
        if (name === 'reminders') {
          await this.jobs.sweepExpiringSoon();
          await this.jobs.sweepCheckinDay();
          await this.jobs.sweepBalanceReminders();
          await this.jobs.sweepReviewNudges();
          await this.jobs.dispatchQueued();
          await this.jobs.healStuckBookings();
        }
        if (name === 'noshow-sweep') { await this.jobs.sweepCompletions(); await this.jobs.raiseNoShowDisputes(); }
      }, { connection: conn });
    }
    // Media compression worker (rate-limited: concurrency 2, CPU-light per §11.3).
    new Worker(QUEUES.media, async (job) => {
      // Lightweight warm-grade normalization step would run here (sharp/ffmpeg).
      // Requires ffmpeg/sharp at deploy; without it, original file stays served.
      return { ok: true, mediaId: (job.data as any)?.mediaId };
    }, { connection: conn, concurrency: 2 });
  }
}
