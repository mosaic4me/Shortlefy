# Shortlefy — Build Progress (honest tracker)

Rule: an item is `[x]` only when code exists, is wired to the real schema/endpoints,
and is verified (backend: `tsc` + `jest`; Flutter: `flutter analyze` once SDK present).
Anything stubbed, thin, or unverified stays `[ ]` with a reason. Updated every work session.

**Verified baseline (2026-09-16, session 2):** backend `tsc --noEmit` clean, `nest build` ok,
`jest` 20/20 pass. Migrations 002 (owner_decision) + 003 (wishlist) added, migrate script
applies 001→003 — still NOT run against live PG (no infra on this machine).
Flutter SDK still NOT installed — Dart authored, NOT analyzed.

## 1. Backend foundation
- [x] NestJS + Fastify adapter TS project builds
- [x] Full §12 DDL migration incl. `EXCLUDE USING gist` double-booking constraint (file-verified by test; NOT run against live PG)
- [x] Redis + BullMQ queues module + repeatable schedules (code only; no live Redis tested)
- [x] MinIO/S3 storage abstraction + presign helper (no live MinIO tested)
- [x] `docker-compose.yml` (postgres+postgis, redis, minio, backend)
- [ ] Migration + seeds RUN against live Postgres (needs infra)
- [ ] Media compression worker does real work (currently returns `{ok:true}` stub; needs sharp/ffmpeg at deploy)

## 2. Auth & identity
- [x] Phone OTP request/verify (Termii interface; stub mode without key, prod refuses)
- [x] Email/password signup + login, JWT bearer guard, role endpoint
- [x] `IdentityVerificationProvider` interface + Youverify concrete (stub without key)
- [x] Owner onboarding FSM: become-host → bank add (Paystack resolve when key) → host terms → `pending_review`
- [ ] First-payment identity gate is enforced at pay-init; admin manual KYC override endpoint (missing)
- [ ] Google/Apple social sign-in (not started — needs OAuth client IDs)
- [ ] NDPA consent capture + deletion-request flow (schema present, endpoints missing)

## 3. Properties + wizard + media + amenities
- [x] Search (active-only, address redacted), detail (full address only `?for_booking=confirmed`)
- [x] Draft create + per-step PATCH, amenities set, media add (enqueues compress), agreement versioning
- [x] Submit gate (≥8 photos + agreement), pause, duplicate
- [x] Availability endpoint (bookings + blocks), manual blocks
- [x] Amenity (§7.6) + locations + platform_config + curated_collections seeds (files; not run live)
- [ ] Advance-notice + min/max-nights enforced in SEARCH (only enforced at booking create)
- [ ] Photo warm-grade normalization (stub — see 1.)
- [ ] 60s video length validation (missing — schema accepts any video)

## 4. Booking engine
- [x] `reserved_unpaid` hold via exclusion constraint, expiry job, no-show system-dispute sweep
- [x] Agreement acceptance record + receipt endpoint
- [x] Check-in (first event wins, starts 24h clock, seeds pending wallet entry)
- [x] Extension as linked row
- [x] Request-to-book owner approve/decline endpoints + `owner_decision` (migration 002); pay-init gated on approval for request-mode
- [x] Guest/owner CANCEL with `refundBasisPoints` computation + ledger reversal (provider refund call still pending live keys)
- [x] Long-stay 28-day incremental payout split seeded at check-in; release job keys off `available_at`
- [x] Agreement receipt as print-ready HTML template (chromium→PDF at deploy; binary PDF pending)
- [ ] Geofence 500m check on guest self check-in (method recorded, distance not validated)

## 5. Payments + wallet + payouts
- [x] Paystack init + `x-paystack-signature` verify; Monnify init + signature verify
- [x] Webhook-only transition to `confirmed` + pending wallet credit + notifications (idempotent)
- [x] Transfer webhook: success / fail-with-recredit
- [x] Release job (`checked_in+24h`, skips open disputes) + owner notify
- [x] Withdraw: live balances, verified-bank check, row-locked debit, idempotency key, Paystack transfer/recipient
- [x] Dispute-open AUTO-HOLDS wallet entry to `held` + booking → `disputed` + both-party notify (new `disputes` module)
- [x] Deposit+balance: `deposit_amount_kobo` + `balance_due_at` set at booking; sweep job auto-cancels past-due unpaid balances (live tokenized auto-charge pending keys)
- [ ] Monnify withdrawal/disbursement execution (withdraw path is Paystack-only; `provider=monnify` records stub code)
- [ ] Daily reconciliation AUTO-HEAL (report query only; no provider-list cross-check — needs live keys)
- [ ] Refund-to-guest execution via provider (dispute `refund_*` only reverses ledger; no provider refund call)

## 6. `shortlefy_ui` design system
- [x] Colors, Fraunces+Inter type (tabular prices), ShortlefyTheme guest/owner, GlassPanel, buttons, PropertyCard + VerifiedBadge
- [ ] `flutter analyze` clean (NO — SDK not installed; unverified)
- [ ] Inputs/badges/empty-state/error-state widgets (screens use raw Material inputs today)

## 7. Guest app (§7 order)
- [x] Discover wired to `/properties/search`; Detail wired with agreement checkbox gate; Checkout wired (create→accept→pay→poll); Trips wired (list + I've-arrived)
- [x] Wishlist server boards (migration 003 + endpoints + UI); Inbox threads + send (list endpoint added); Profile NIN/BVN verify UI + role switcher
- [ ] Discover: collections carousel hits `/admin/config` (wrong endpoint, always empty); no date/guest search params; hardcoded checkout dates (2026-10-10/12); no map view
- [ ] Reviews UI (backend done; no Flutter screen)
- [ ] Currency-display preference (cosmetic NGN note only)

## 8. Owner app (§8 order)
- [x] Overview (live balances), Properties 7-step Stepper (draft create wired), Wallet (balances + ledger)
- [x] Onboarding stepper (host → NIN → bank → terms → status); Calendar (availability fetch + block add); Owner inbox (pending requests + approve/decline)
- [ ] Revenue CSV export, occupancy/pricing insights, reservation-window override UI, cancellation template picker in wizard (backend fields exist; UI missing)

## 9. Admin console (§10 order)
- [x] Shell with verification queue / bookings monitor / disputes tabs wired to real endpoints
- [x] Approve/reject buttons (owner + property, reason-required) wired to decision endpoints
- [ ] Dispute resolve actions in UI, commission/config editors, curated-collection manager, analytics charts, user suspend UI

## 10. Notifications / messaging / reviews
- [x] Backend: notifications table + matrix events on booking-confirm/payout/message; Socket.IO gateway + conversation/message endpoints; reviews verified-stay-only + owner response + rating rollup
- [ ] Real FCM/Resend/Termii SEND paths (queued/queued_stub rows only — needs live keys)
- [ ] Flutter messaging UI, notifications list UI, review form UI (missing)

## 11. Tests (money path heaviest)
- [x] 20 unit/contract tests pass (money math, cancellation, deposit, long-stay split, request/dispute contracts, SQL contracts)
- [ ] DB-backed integration tests (Testcontainers/pg-mem for exclusion constraint, webhook→confirm→release→withdraw chain — needs live/embedded PG)
- [ ] Flutter widget tests (none)

## Live-key / human gates (see BUILD_LOG.md)
Paystack, Monnify, Youverify, Termii, FCM, Resend, Google Maps key, merchant CAC accounts,
CBN legal confirmation, first-cohort inspection plan — all flagged, none silently mocked.
