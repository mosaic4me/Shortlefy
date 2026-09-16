# Shortlefy — Premium Shortlet & Stay Marketplace (Nigeria-first)

Single monorepo per Product Blueprint v1.0:

- `backend/` — NestJS (Fastify adapter) + TypeScript. Postgres (full DDL §12 incl. double-booking exclusion constraint), Redis + BullMQ jobs, MinIO/S3 storage, Socket.IO realtime. Paystack primary + Monnify secondary. Wallet ledger with 24h-post-check-in release.
- `app/` — Single Flutter codebase, role-based routing (Guest / Owner / Admin web target), Riverpod state, Drift offline trip cache (never source of truth).
- `packages/shortlefy_ui/` — Shared Obsidian & Gold design system. Every screen consumes this; never inline styles.
- `BUILD_LOG.md` — running operator log incl. all live-API-key gates (nothing silently mocked).

## Quickstart (backend)

```bash
docker compose up -d postgres redis minio
cd backend
cp .env.example .env
npm install
npm run db:migrate   # applies src/database/migrations/001_core_schema.sql
npm run db:seed      # amenities (§7.6) + locations + platform_config
npm run start:dev
```

Jobs run in-process via BullMQ (Redis): `release_pending_payouts` (15 min), `reservation-expiry` (1 min), `reconciliation` (daily), `media-compress` (rate-limited).

## Money path (most-tested)

`POST /bookings` → `POST /bookings/:id/pay` → provider hosted checkout → signature-verified webhook → `confirmed` + `wallet_entries(pending)` → check-in event → T+24h release job → `available` → `POST /wallet/withdraw` (idempotent) → transfer webhook → `success` / auto re-credit on failure.

See `backend/test/money-path.spec.ts`. All money in kobo integers.

## Flutter

```bash
cd app
flutter pub get
flutter run --dart-define=API_BASE_URL=http://localhost:3000 --dart-define=GOOGLE_MAPS_API_KEY=YOUR_KEY
flutter build web --dart-define=API_BASE_URL=https://api.shortlefy.example
```

Admin console = same app, `/admin` routes (web target), same `shortlefy_ui` package.
