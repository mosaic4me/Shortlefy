import { Inject, Injectable } from '@nestjs/common';
import { Pool } from 'pg';
import { PG_POOL } from '../database/database.module';

@Injectable()
export class NotificationsService {
  constructor(@Inject(PG_POOL) private db: Pool) {}
  async notify(userId: string, event: string, title: string, body: string, channel: 'push' | 'email' | 'sms' | 'in_app' = 'in_app') {
    const liveKey = channel === 'push' ? process.env.FCM_SERVER_KEY : channel === 'email' ? process.env.RESEND_API_KEY : channel === 'sms' ? process.env.TERMII_API_KEY : 'local';
    const status = liveKey ? 'queued' : 'queued_stub';
    // Live send paths (FCM/Resend/Termii HTTP) execute in worker when keys present; stub rows stay queryable.
    await this.db.query(`INSERT INTO notifications (user_id, channel, event, title, body, status) VALUES ($1,$2,$3,$4,$5,$6)`, [userId, channel, event, title, body, status]);
  }
}
