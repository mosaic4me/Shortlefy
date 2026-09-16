# Shortlefy — Build Log (running operator flag log)

Per blueprint instruction: flag any point where a third-party provider requires a live API key/account before proceeding past a stub, rather than silently mocking.

## 2026-09-16 — Backend foundation + full build kickoff
- Monorepo scaffolded: `backend/` (NestJS + Fastify adapter, TypeScript), `app/` (single Flutter codebase, role-based routing), `packages/shortlefy_ui` (design system), `docker-compose.yml` (Postgres 15 + PostGIS, Redis 7, MinIO).
- Postgres schema implemented EXACTLY per Blueprint §12 in `backend/src/database/migrations/001_core_schema.sql`, including `btree_gist` + `EXCLUDE USING gist` no-overlap constraint over `daterange(check_in, check_out, '[)')` for statuses (`confirmed`,`checked_in`,`pending_payment_confirmation`,`reserved_unpaid`). Availability/price/wallet are server-authoritative (§2 principle 3).
- Money = integers (kobo) everywhere. No float. No card data in DB — only provider references + tokenized auth codes (§14.5).
- Settlement model implemented literally per §4 + §14: pay-in-full or deposit+balance at booking → `payment_transactions` success only on signature-verified webhook (never client callback alone) → `wallet_entries(status='pending')` → `release_pending_payouts` job flips to `available` at `checked_in_at + 24h` iff no open dispute → manual `Withdraw` → Paystack Transfer / Monnify Disbursement with idempotency key; failure re-credits.
- Reservation hold: `reserved_unpaid` + `reservation_expires_at` per-property `reservation_hold_minutes` (default 120, min 30, max 1440); server-side expiry job, not client timer (§4.5).

## 2026-09-16 — Session 6: notification sweeps, support threads, rails, upload pipeline
- `notifications` dedupe convention: `data={booking_id, window}` per event; sweeps run every 10 min.
- Support threads are booking-less/owner-less conversations; guest↔owner guards null-safe.
- Monnify single-disbursement + Paystack refund implemented, both stub-gated on live keys.
- Media upload: `@fastify/multipart` (100MB) + SigV4 `putObject` (no SDK). Needs `S3_ACCESS_KEY/SECRET` + live MinIO; gallery-pick Flutter path authored but UNVERIFIED (no SDK).
- New live-key-adjacent gates: `GOOGLE_CLIENT_ID` (social), S3 creds (upload). No silent mocks.

## Third-party live-key gates (stubs are explicit, never silent mocks)
1. **Paystack** — needs `PAYSTACK_SECRET_KEY` (+ merchant CAC registration per §21.4) for live init/transfer/webhook (`paystackSignature` verify). Without it, `PaystackService` runs in `stub` mode and webhooks must use `x-paystack-signature` of test secret; transfers are queued not executed. Code: `backend/src/payments/paystack.service.ts`.
2. **Monnify** — needs `MONNIFY_API_KEY/SECRET_KEY/CONTRACT_CODE` + webhook secret. Secondary/redundancy rail; same stub behavior. Code: `backend/src/payments/monnify.service.ts`.
3. **KYC / IdentityVerificationProvider** — interface `backend/src/identity/identity-verification.interface.ts`; concrete default = **Youverify** (decision: Youverify picked first — Nigeria NIN/BVN coverage + documented API; swappable to Smile Identity/Prembly via interface, no caller changes). Needs `YOUVERIFY_API_KEY`. Without it, verification stays `pending` and first-payment gate blocks (by design §7.1), admin can manually override with audit log.
4. **SMS/OTP** — `SmsProvider` interface; concrete default = **Termii** (decision: Termii picked first — cheapest verified Nigerian SMS route at build time; Africa's Talking kept as drop-in alternative). Needs `TERMII_API_KEY`. Without it, OTP is logged to server console in non-production only and marked `stub` in response; production refuses to send.
5. **Push** — Firebase Cloud Messaging needs `FCM_SERVICE_ACCOUNT_JSON` / `FCM_SERVER_KEY`. Without it, push calls are queued in `notifications` table with `channel='push'`, `status='queued_stub'`.
6. **Email** — Resend (default, `RESEND_API_KEY`) with Postmark-compatible interface. Without key, emails queued as stubs + agreement PDF still generated locally.
7. **Maps** — Google Maps SDK key required in Flutter (`--dart-define=GOOGLE_MAPS_API_KEY=`); Mapbox fallback path documented in `app/lib/core/maps.ts`. Exact-address redaction pre-booking enforced server-side (approx radius circle payload, never full `address_line` until `confirmed`).
8. **Object storage** — MinIO self-hosted via compose (`MINIO_ROOT_USER/PASSWORD`, bucket `shortlefy-media`). S3-compatible interface so migration to managed S3 is config-only. Media compression job is queued + rate-limited (BullMQ), lifecycle rule to archive inactive >12 months (§11.3).
9. **Infra** — Postgres/Redis/MinIO run as isolated compose services. No local ML. Image grade normalization = lightweight brightness/contrast/WB step, not AI generation. Operator alert: plan external object-storage migration before media exceeds ~100GB NVMe (§11.3).
10. **Legal/compliance (human-required, §21)** — final brand name/assets; KYC commercial choice; CBN wallet-as-internal-ledger confirmation before scaling GMV; merchant CAC accounts; physical-inspection seeding plan for first Lagos/Abuja cohort.

## Decisions taken under §2 principles (noted in code comments with `ASSUMPTION`)
- Youverify over Smile/Prembly (interface-swappable); Termii over Africa's Talking (interface-swappable); Fraunces + Inter fonts (closest license-appropriate Google Fonts); NestJS with Fastify adapter (satisfies "NestJS or Fastify" + Mosaic stack consistency); BullMQ on Redis for all jobs; Socket.IO for messaging/live booking events.
