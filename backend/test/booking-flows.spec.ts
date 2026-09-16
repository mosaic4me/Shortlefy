import { BookingsController } from '../src/bookings/bookings.controller';
import { PaymentsController } from '../src/payments/payments.controller';

// Controller flows with a stub pg Pool — verifies decision/cancel/pay-gate logic
// (query sequencing + guards + refund math) without a live Postgres.
class FakeClient {
  constructor(private pool: FakePool) {}
  queries: string[] = [];
  async query(text: string, params?: any[]) {
    this.queries.push(text);
    return this.pool.query(text, params ?? []);
  }
  release() {}
}

class FakePool {
  calls: { sql: string; params: any[] }[] = [];
  constructor(private handler: (sql: string, params: any[]) => any[] | null) {}
  async query(text: string, params: any[] = []) {
    if (text === 'BEGIN' || text === 'COMMIT' || text === 'ROLLBACK') return { rows: [] };
    this.calls.push({ sql: text, params });
    const rows = this.handler(text, params);
    if (rows === null) throw new Error('unexpected_query: ' + text.slice(0, 80));
    return { rows };
  }
  async connect() { return new FakeClient(this) as any; }
  notified(): boolean { return this.calls.some((c) => c.sql.includes('INSERT INTO notifications')); }
  handle(sql: string, params: any[]) { return this.handler(sql, params); }
}

const OWNER_ID = 'owner-1';
const USER_ID = 'user-1';
const BOOKING_ID = 'booking-1';

function bookingRow(over: any = {}) {
  return {
    id: BOOKING_ID, booking_code: 'SHF-ABC123', property_id: 'prop-1', guest_id: USER_ID,
    owner_profile_id: OWNER_ID, booking_mode: 'request', status: 'reserved_unpaid',
    check_in_date: '2030-06-01', total_amount_kobo: 8400000, owner_payout_kobo: 7040000,
    cancellation_policy_snapshot: 'flexible', agreement_id: 'agr-1', nights: 3, owner_decision: null,
    ...over,
  };
}

function ownerBookingPool(bk: any) {
  return new FakePool((sql) => {
    if (sql.includes('FROM bookings b JOIN properties p')) return [bk];
    if (sql.includes('FROM owner_profiles WHERE user_id')) return [{ id: OWNER_ID }];
    if (sql.startsWith('UPDATE bookings SET owner_decision')) return [{ ...bk, owner_decision: 'approved' }];
    if (sql.includes(`status='cancelled_by_owner'`)) return [{ ...bk, status: 'cancelled_by_owner' }];
    if (sql.includes('INSERT INTO notifications')) return [];
    if (sql.includes('UPDATE bookings SET status=$2')) return [];
    if (sql.includes('UPDATE wallet_entries SET status=')) return [];
    return null;
  });
}

describe('request-to-book decisions', () => {
  test('owner approve unlocks payment (notification sent)', async () => {
    const pool = ownerBookingPool(bookingRow());
    const ctl = new BookingsController(pool as any);
    const out = await ctl.approve({ user: { sub: USER_ID } }, BOOKING_ID);
    expect(out.owner_decision).toBe('approved');
    expect(pool.notified()).toBe(true);
  });
  test('non-owner cannot approve', async () => {
    const pool = new FakePool((sql) => {
      if (sql.includes('FROM bookings b JOIN properties p')) return [bookingRow()];
      if (sql.includes('FROM owner_profiles WHERE user_id')) return [{ id: 'someone-else' }];
      return null;
    });
    const ctl = new BookingsController(pool as any);
    await expect(ctl.approve({ user: { sub: 'intruder' } }, BOOKING_ID)).rejects.toThrow();
  });
  test('owner decline cancels booking', async () => {
    const pool = ownerBookingPool(bookingRow());
    const ctl = new BookingsController(pool as any);
    const out = await ctl.decline({ user: { sub: USER_ID } }, BOOKING_ID);
    expect(out.status).toBe('cancelled_by_owner');
  });
});

describe('cancellation refunds', () => {
  test('guest flexible cancel far-future = full refund basis', async () => {
    const pool = new FakePool((sql) => {
      if (sql.includes('FROM bookings b JOIN properties p')) return [bookingRow({ status: 'confirmed' })];
      if (sql.includes('FROM owner_profiles WHERE user_id')) return [];
      if (sql.includes('SELECT user_id FROM owner_profiles WHERE id=')) return [{ user_id: 'owner-user-1' }];
      if (sql.includes('UPDATE bookings SET status=$2')) return [];
      if (sql.includes('UPDATE wallet_entries SET status=')) return [];
      if (sql.includes('INSERT INTO notifications')) return [];
      return null;
    });
    const ctl = new BookingsController(pool as any);
    const out = await ctl.cancel({ user: { sub: USER_ID } }, BOOKING_ID, {});
    expect(out.refund_basis_points).toBe(10000);
    expect(out.refund_due_kobo).toBe(8400000);
  });
});

describe('pay-init approval gate', () => {
  const stubProvider = { initializeTransaction: jest.fn() };
  test('request-mode without owner approval is blocked before provider init', async () => {
    const pool = new FakePool((sql) => {
      if (sql.includes('FROM bookings b JOIN users u')) return [bookingRow({ status: 'reserved_unpaid', owner_decision: null })];
      return null;
    });
    const ctl = new PaymentsController(pool as any, stubProvider as any, stubProvider as any);
    await expect(ctl.initPay({ user: { sub: USER_ID } }, BOOKING_ID, { provider: 'paystack' })).rejects.toThrow('owner_approval_required');
    expect(stubProvider.initializeTransaction).not.toHaveBeenCalled();
  });
});
