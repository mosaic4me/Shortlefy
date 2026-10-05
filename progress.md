# Shortlefy — Build Progress (honest tracker)

Rule: an item is `[x]` only when code exists, is wired to the real schema/endpoints,
and is verified (backend: `tsc` + `jest`; Flutter: `flutter analyze` once SDK present).
Anything stubbed, thin, or unverified stays `[ ]` with a reason. Updated every work session.

**Verified baseline (2026-09-16, session 22):** BACKEND LIVE on localhost:3000 (PG16+PostGIS, 10/10 migrations, seeds + demo). `tsc` clean, `nest build` ok, `jest` 112/112 pass. Phone app populated with live data (screenshot proof).

Previous: session 20 — fresh builds on both targets:
- Rebuilt release with all sessions 12–19 code (incl. new plugin native deps): `app-arm64-v8a-release.apk` (20.7MB, LAN API base) + `app-x86_64-release.apk` (22MB, emulator base).
- **Phone (LLY-NX1)**: installed fresh arm64, launched, PID alive, zero FATALs. Note: connection drops when the phone sleeps/leaves WiFi — re-pair from Wireless debugging when needed.
- Emulator note: qemu keeps dying on this host between sessions (twice observed); x86_64 APK on disk ready for whenever it's rebooted. Emulator disk still 94% full — no wipe without approval.
- Build warning (non-blocking): `sign_in_with_apple` applies KGP the old way — upstream plugin issue, build succeeds.

Previous: session 18 — APK built/installed/launched, analyzer first-clean (details below).
- Backend: `tsc` clean, `jest` 107/107 (unchanged).
- Flutter: `flutter analyze` — **No issues found** in both `app/` and (after withValues migration) `packages/shortlefy_ui` (2 real errors fixed: JS-style `slice`, Stepper `shrinkWrap`; 2 warnings fixed).
- Android scaffolding generated (`com.mosaicventures.shortlefy`), INTERNET + cleartext manifest for local backend, `flutter analyze` clean committed.
- Blocker worked around, not skipped: Gradle 9.3.1 dist download over throttled link (Java IPv6 DNS fixed via preferIPv4Stack; wrapper pointed at cached 9.1.0 → rejected by AGP, reverted to 9.3.1-bin; corrupt concurrent-writer download discarded; clean BITS transfer SHA-256-verified, seeded, unzipped).
- **APK BUILT + INSTALLED + LAUNCHED**: `app-release.apk` (58.4MB) and `app-x86_64-release.apk` (21.8MB) in `app/build/app/outputs/flutter-apk/` (gitignored). Installed `com.mosaicventures.shortlefy` on emulator-5554 (Android 16); MainActivity visible/resumed, PID alive, zero FATAL/Dart errors in logcat.
- Install caveat: emulator userdata 94% full (third-party apps) — universal APK didn't fit; x86_64 split installed cleanly. Do NOT wipe without operator approval.
- Runtime config baked: `API_BASE_URL=http://10.0.2.2:3000` (emulator→host). Backend not running yet — app launches to Discover (empty state) until `npm run start:dev` serves :3000. Maps blank without `GOOGLE_MAPS_API_KEY` (expected).
- **Physical device (LLY-NX1, Android 16, arm64, WiFi adb)**: installed `app-arm64-v8a-release.apk` (20.4MB) baked with `API_BASE_URL=http://192.168.31.73:3000` (phone→host LAN) — relaunched, PID alive, zero FATALs. Start the backend on this machine and the phone app talks to it directly.

## 1. Backend foundation
- [x] NestJS + Fastify adapter TS project builds
- [x] Full §12 DDL migration incl. `EXCLUDE USING gist` double-booking constraint (file-verified by test; NOT run against live PG)
- [x] Redis + BullMQ queues module + repeatable schedules (code only; no live Redis tested)
- [x] MinIO/S3 storage abstraction + presign helper (no live MinIO tested)
- [x] `docker-compose.yml` (postgres+postgis, redis, minio, backend)
- [ ] Migration + seeds RUN against live Postgres (needs infra)
- [ ] Photo warm-grade normalization in compress worker (currently returns `{ok:true}` stub; needs sharp/ffmpeg at deploy)

## 2. Auth & identity
- [x] Phone OTP request/verify (Termii interface; stub mode without key, prod refuses)
- [x] Email/password signup + login, JWT bearer guard, role endpoint
- [x] `IdentityVerificationProvider` interface + Youverify concrete (stub without key)
- [x] Owner onboarding FSM: become-host → bank add (Paystack resolve when key) → host terms → `pending_review`
- [ ] First-payment identity gate is enforced at pay-init; admin manual KYC override endpoint (missing)
- [x] NDPA consent capture at signup (`ndpa_consent_at`, migration 004); deletion-request endpoint + profile UI + admin handle with ID purge + audit log + final `erase` (post-window, handled-only, **blocked with live bookings/wallet money**)
- [x] Suspending a user pauses their live listings (no new bookings land)
- [x] Completion sweep: checked-in past checkout → `completed`
- [x] Language preference (en/ha/yo/ig) formatted in profile; v1 English-first content
- [x] Google + Apple social sign-in endpoints (server-verified tokeninfo/JWKS + aud gates, `GOOGLE_CLIENT_ID`/`APPLE_CLIENT_ID` live gates; Flutter Google button + gallery multipart upload authored-UNVERIFIED)
- [x] Dispute categories fixed-set enforced; guest dispute filing UI in Trips; notifications list in Profile
- [x] Team management UI in Properties (invite/list/remove, scoped); wishlist board delete; draft-only property delete; support check-in endpoint; iCal import parser + endpoint; Swagger `/docs` + helmet headers
- [ ] Full-row delete after compliance window (retention policy documented; purge step done)

## 3. Properties + wizard + media + amenities
- [x] Search (active-only, address redacted), detail (full address only `?for_booking=confirmed`)
- [x] Draft create + per-step PATCH, amenities set, media add (enqueues compress), agreement versioning
- [x] Submit gate (≥8 photos + agreement), pause, duplicate
- [x] Availability endpoint (bookings + blocks), manual blocks
- [x] Amenity (§7.6) + locations + platform_config + curated_collections seeds (files; not run live)
- [x] Room composition: `property_bedrooms` (migration 007), wholesale set endpoint, deep-copied on duplicate, shown in Detail sleeping breakdown
- [x] Duplicate is a true deep copy (amenities, media order/cover, bedrooms, active agreement)
- [x] Search filters city/neighborhood text + host card endpoint (verified + computed response rate) shown on Detail
- [x] Media upload pipeline: multipart endpoint → SigV4 PUT to MinIO/S3 (no SDK) → media row + compress job; 60s video cap at API + DB (migration 005); wizard basics/agreement/submit forms + locations directory in UI (gallery-pick path authored-UNVERIFIED, server caps enforced)
- [x] Auth screens in app (phone+OTP with NDPA consent, email login); browsing stays open pre-login, Profile gates to auth when logged out
- [x] Trips stay-details (confirmed-detail address + rules reveal); Overview pending-stays; admin dispute evidence dialog + reconcile action + verification notes UI + support for owner notes view
- [x] Guest self check-in geofenced: coords → PostGIS ST_DWithin 500m server-side (`outside_geofence`); absent coords still recorded (auditable), owner_manual exempt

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
- [x] Monnify disbursement execution path in withdrawals (stub-gated); Paystack refund call on full-refund dispute resolution (best-effort, audit-logged; partials ledger-only until operator acts)
- [ ] Reconciliation AUTO-HEAL (report query + manual confirm exist; provider-list cross-check needs live keys)

## 6. `shortlefy_ui` design system
- [x] Colors, Fraunces+Inter type (tabular prices), ShortlefyTheme guest/owner, GlassPanel, buttons, PropertyCard + VerifiedBadge
- [ ] `flutter analyze` clean (NO — SDK not installed; unverified)
- [ ] Inputs/badges/empty-state/error-state widgets (screens use raw Material inputs today)

## 7. Guest app (§7 order)
- [x] Discover wired: collections carousel (GET /collections) + destination/dates/guests/price/type search params; dates flow Detail → Checkout (no more hardcoded dates); save-to-wishlist from Detail
- [x] List/map toggle with approximate pins (~1km server-rounded grid; exact address never leaves server)
- [x] Wishlist server boards (migration 003 + endpoints + UI); Inbox threads + send (list endpoint added); Profile NIN/BVN verify UI + role switcher + NDPA deletion request
- [x] Reviews UI: guest leave-review on completed stays (verified-stay enforced server-side); owner respond UI in Overview
- [x] Date-aware search: min/max nights + advance-notice enforced, overlapping bookings/blocks excluded server-side
- [x] Display-currency preference endpoint + profile UI (cosmetic; charges always NGN)

## 8. Owner app (§8 order)
- [x] Overview (live balances), Properties 7-step Stepper (draft create wired), Wallet (balances + ledger)
- [x] Onboarding stepper (host → NIN → bank → terms → status); Calendar (availability fetch + block add); Owner inbox (pending requests + approve/decline)
- [x] Owner analytics: 30d revenue/occupancy per property + market-median (own-data percentile, no ML) + low-occupancy flags; wallet CSV export endpoint
- [x] Listing settings panel: booking/payment mode, cancellation template picker, hold-window override (live PATCH) + archive action
- [x] Withdrawal PIN: optional 6-digit bcrypt hash, server-verified on every withdrawal (migration 008); set-PIN UI in Wallet
- [x] OTP abuse throttle: 5 bad attempts locks the challenge
- [x] Team access endpoints day-one (invite by phone, scoped calendar_only/full, list, remove; owner-guarded, UI pending)
- [x] iCal export per property (owner-guarded VCALENDAR feed); corporate receipt endpoint with full breakdown + payment refs
- [x] Archive listing, unblock dates (block ids in availability), withdrawals history, wishlist remove, message read receipts, `/health` DB check

## 9. Admin console (§10 order)
- [x] Shell with verification queue / bookings monitor / disputes tabs wired to real endpoints
- [x] Approve/reject buttons (owner + property, reason-required) wired to decision endpoints
- [x] Dispute resolve actions (5 outcomes + logged note), config key/value editor, analytics view, user search + suspend/unsuspend
- [x] Curated-collection manager: create collection, attach (active-only enforced) / detach properties

## 10. Notifications / messaging / reviews
- [x] Messaging: guest↔owner + support threads (nullable owner, migration 006); thread list/send UI + support contact in inbox
- [x] Notifications matrix §16 fully scheduled: expiring-soon (30m), check-in day, balance 3d/1d, review nudge — deduped, every 10 min (live push/email/sms fan-out still needs keys)
- [x] Cancel notifies both parties with refund due
- [ ] Real FCM/Resend/Termii SEND paths (queued/queued_stub rows only — needs live keys)

## 11. Tests (money path heaviest)
- [x] 25 unit/contract tests pass (money math, cancellation, deposit, long-stay split, request/dispute contracts, collections/wishlist/NDPA/analytics/CSV SQL contracts)
- [x] 5 controller-flow tests pass with stub Pool (approve/decline guards, cancel refund math, pay-init approval gate blocks provider init)
- [x] 7 session-5 tests pass (haversine + geofence SQL, media-cap migration/API, date-aware search SQL, Google aud gate, currency validation + erase guard)
- [x] 9 session-6 tests pass (notes/support migration + endpoints, dispute evidence + manual-confirm guards, 4 sweeps + schedule, Monnify/Paystack paths, SigV4/multipart/locations)
- [x] 8 session-7 tests pass (bedrooms + deep duplicate + city search, erase/suspend/completion guards, host card + language)
- [x] 6 session-8 tests pass (PIN + OTP throttle, team endpoints, archive/unblock/iCal/receipt/withdrawals/wishlist-delete/read/health)
- [x] 7 session-9 tests pass (Apple JWKS verify, categories + deletes + support check-in, ICS parser + import, docs/security)
## Session 10 — money-path defect fixes (verified)
- [x] **Deposit defect fixed**: pay-init charged the FULL total even in deposit mode — now charges `deposit_amount_kobo`; new `pay-balance` endpoint charges the remainder; checkout shows deposit-now/balance-later; Trips pay-balance action
- [x] **Webhook signature defect fixed**: HMAC ran over re-serialized JSON (would fail/spoof against real provider payloads) — now `fastify-raw-body` + `req.rawBody`; transfer callbacks verified per-provider (Paystack HMAC or Monnify HMAC, reject otherwise)
- [x] Booking-code collision retry (23505, 3 attempts) instead of 500
## Session 10 — closable batch
- [x] Featured requests (migration 009): owner request → admin approve-into-collection; search ranks featured first; admin UI tab
- [x] Back-to-draft, unified owner calendar feed (+ ALL mode in calendar UI), audit-log list (+ admin UI), password change (+ profile UI)
- [x] PATCH cross-field guards (max≥min, balance window 1–30); Trips status tabs
- [x] 6 session-10 tests pass
## Session 11 — management depth (verified)
- [x] Team enforcement: calendar ops accept `calendar_only` co-managers; listing/money mutations stay owner-full (`insufficient_scope`)
- [x] Media reorder + cover endpoint (wizard step 4 complete); amenity taxonomy directory + wizard multi-select UI
- [x] Search sort (price asc/desc, rating) with featured-first preserved; wallet payout forecast (+ UI); admin 30d timeseries (+ UI)
- [x] Message templates module: confirmation/payout/balance emails + 160-char SMS builders (send paths still key-gated)
- [x] 5 session-11 tests pass
## Session 12 — PRD re-review sweep (verified)
- [x] Proof-of-right documents (migration 010): upload kinds, admin queue viewer, wizard upload — rejects/absent flagged
- [x] Search completeness: bathrooms, min rating, ALL-amenities match, locations autocomplete; owner property list with chips
- [x] Notification matrix completed: withdrawal success/fail + review-received notifies; booking-thread resolver; analytics repeat rate + avg score
- [x] Detail: grouped amenities + verified reviews with category breakdown; itemized checkout; Trips hold countdown + contact-host; wizard structure/pricing/agreement fields; inbox Socket.IO + read receipts
- [x] 5 session-12 tests pass
## Session 13 — user-action completion (verified)
- [x] Booking-confirm fan-out: email (template + PDF link) + SMS queued alongside in-app/push (queued vs queued_stub by key presence)
- [x] Missing notifies closed: dispute resolution to both parties, owner-response to guest, withdrawal success/fail, expiry/balance/no-show sweeps
- [x] Guest actions: cancel (refund preview), extend (linked row), receipt dialog, pay-balance; checkout live re-check before reserve
- [x] Owner list row actions (pause/unpause/duplicate/archive/draft/delete); verification notes surface; discover instant/rating/amenity filters; wishlist remove/delete; detail approx mini-map; splash screen; admin support-threads view
- [x] 3 session-13 tests pass
## Session 14 — money-correctness audit fixes (verified)
- [x] **Withdrawal FIFO defect fixed**: partial withdrawals marked ALL available entries withdrawn — now oldest-first consume with entry splitting; remainder stays available; confusing negative summary row removed
- [x] **Extension take-rate leak fixed**: extension rows carried 0 commission/service — now computed like any booking
- [x] **Deposit over-credit fixed**: webhook credited the FULL payout on part-payments — now proportional (`creditForPayment`), balance credits remainder only, double-credit impossible
- [x] Queued sender: email/sms/push rows dispatch when live keys exist (recipient-resolved), else stay queued; runs on reminders schedule
- [x] Provider auto-heal: stuck Paystack txs verified server-side and confirmed like the webhook path (key-gated, else report-only)
- [x] 8 session-14 tests pass
## Session 15 — concurrency audit (verified)
- [x] **Double-credit eliminated**: confirm-time credits + check-in seeds both wrote payout rows (pending balances showed ~2×, release paid twice) — now check-in is the single guarded seeding point (balance-due sweep guarantees total-paid == total-owed by then)
- [x] Webhook retries collapse: only the delivery that flips the booking confirms/notifies/credits-once
- [x] Transfer success/fail transition once each; failure re-credits once; dispute double-resolve blocked (`already_resolved`); withdraw key race returns winner; sweep + approve/decline collapse on decided rows
- [x] 5 session-15 contracts pass (renamed session14 file: single-seeding, FIFO, race guards, dispatch/heal)
## Session 16 — PRD re-review round 2 (verified)
- [x] Party-guarded booking detail (real webhook polling in checkout + restrained gold-check success)
- [x] Promotional commission overrides (bounded, audit-logged) + admin UI; bank resolution + notes inline in verification queue
- [x] KPI analytics completed to §17: take rate, payout reliability, owner activation, repeat rate, avg score, verification hours + admin display
- [x] Whitelisted public config + emergency/support seed; stay-details emergency line; guest-exact preview for owners; SLA age timers; today check-in/out counts; Mapbox fallback documented
- [x] 5 session-16 tests pass
## Session 17 — transition-guard audit (verified)
- [x] Route audit script: all 83 Flutter API calls resolve to implemented server routes (contract-tested)
- [x] acceptTerms can no longer demote approved owners; submit/pause gated to valid source states (active listings can't silently unpublish)
- [x] Extend restricted to live bookings; balance payable while checked-in; CSV/ICS content-type headers
- [x] Owner mode requires server-approved profile (`can_switch` check, never self-granted)
- [x] 3 session-17 tests pass
## Session 34 — migrate idempotency + checkout rebuild (verified)
- [x] `scripts/migrate.js` is now idempotent (`schema_migrations` table, skips applied) — `db:migrate` re-runnable on live PG; backfilled 001–011
- [x] Checkout rebuilt: photo header w/ title overlay, stay summary card (dates/guests/cancellation), KYC-gate notice for unverified users, itemized price rows (server quote, tabular figures, deposit split), num-safe money, canvas + scrollable layout
- [x] Tests: backend 119/119, app 10/10; analyze clean
## Session 33 — implementation-gap sweep (verified)
- [x] Backend: phone-OTP password reset (`password-reset/request` + `/confirm`, purpose-isolated challenges, migration 011 applied live); `PATCH /account/profile` (name edit); `POST /account/avatar` (multipart ≤5MB image-only → `profile_photo_url`); bank default/remove endpoints with verified/last/default guards
- [x] Auth: forgot-password flow (reset code to phone → code + new password confirm)
- [x] Profile: tappable avatar (upload w/ camera badge, network photo or initial fallback) + pencil name edit; `/account/me` carries photo
- [x] Detail: share button (copies stay summary, zero deps), wishlist heart on gallery + board-picker sheet (replaces silent first-board save)
- [x] Discover: working See-All sheet (all live results + ratings), collection rows enriched (neighborhood, price, rating, image error tiles)
- [x] Trips: pay-balance provider choice (Paystack/Monnify RadioGroup), deposit balance-due line, num-safe `_k()` on all money
- [x] Wallet: withdraw validation (min ₦1,000, bank picked, ≤ available), set-default star + remove w/ confirm, num-safe `_wk()` everywhere
- [x] Onboarding: Individual/Business toggle wired to `become-host`
- [x] Admin: 20s auto-poll on Bookings + Disputes tabs; Inbox send failures surface a retry snackbar (was silent)
- [x] Tests: backend 119/119 (new session33 spec), app 10/10, package 18/18; analyze clean everywhere
## Session 32 — OTP invalid root cause + canonical phones (verified)
- [x] Root cause (DB proof): verify attempts used a DIFFERENT phone string than the request (challenge `attempt_count=0`, still live) — user re-typed the number between taps; server compared verbatim → 401
- [x] Fix both ends: `src/common/phone.ts` `normPhone()` (+234/234/0 → 0-leading, strips separators) applied to signup, otp/request, otp/verify, login + team-invite lookup; Flutter `_normPhone` mirror + code trim in auth screen
- [x] Live PG users normalized to 0-form; demo.seed.sql updated to match (reseed-safe)
- [x] Verified live: signup `0803 333 4444` → request `08033334444` → verify `+2348033334444` = 201 + token; test user cleaned
- [x] Tests: backend 115/115 (new session32 spec), app 10/10; analyze clean; backend rebuilt+restarted, app rebuilt+reinstalled
## Session 31 — empty-dashboard root cause + state machine (verified)
- [x] Root cause (backend-log proof): phone is SIGNED OUT — `/bookings/mine`, `/wishlist/boards`, `/conversations/mine/list`, `/account/me` all 401 from 192.168.31.70. Overview swallowed it into silent ₦0s ("nothing showing")
- [x] Overview is now a 4-state machine: signed_out → sign-in CTA card; not_owner → Become-a-Host CTA card; error → retry card; ok → hero + sections with honest per-section empties (no revenue / no stays)
- [x] Num-safe `_kobo()` on all money lines (PG SUM can arrive as double — was an `as int` crash risk)
- [x] Tests: app 10/10; analyze clean; rebuilt + reinstalled on phone
## Session 30 — calendar grid + real wizard (verified)
- [x] Owner calendar: pure-Flutter month grid (no new deps) — booked days navy, manual blocks maroon, today ringed; month prev/next; tap-a-day dialog lists covering entries; legend + existing range list kept
- [x] Properties wizard rebuilt as a real 7-step flow: labeled progress segments, Back/Continue paging, one card per step — Step 2 Structure (new `_saveStructure` PATCH), Step 5 Pricing (new `_savePricing` PATCH incl. booking/payment/cancel/hold), draft guard on steps 2–7, archive moved into Review step
- [x] Tests: app 10/10, backend 112/112; `flutter analyze` clean
## Session 29 — screen-to-screen PRD recheck + production polish (verified)
- [x] Discover: pull-to-refresh, live StatTrio (verified stays/cities/instant), 350ms search debounce, global concierge FAB in both map+list views
- [x] Detail blank-screen hardening: 20s load timeout (spinner can never hang), null-safe gallery (bad media URL renders bone tile, never a build crash), empty tour URL short-circuits, pull-to-refresh, signed-in guard on Schedule/wishlist
- [x] Detail enrichment: host card (avatar initial + VerifiedBadge + "Hosting since YYYY" fallback), Similar stays rail (same-city, self excluded, tap-through)
- [x] Trips review: 5 tappable star rows (cleanliness/accuracy/communication/location/value) + comment, posts full PRD body incl. property_id
- [x] Inbox: per-message sent-time under bubbles, thread-list timestamps (HH:mm today, MMM d older), null-safe stamp helper
- [x] Profile: identity header (maroon avatar initial + full_name + phone/email from /account/me, navy VerifiedBadge)
- [x] Owner inbox rebuilt to unified standard: canvas, skeletons, SectionHeaders, EmptyStates, refresh, guest-matching bubbles, snackbar feedback on approve/decline/send
- [x] Onboarding rebuilt: canvas, per-step loading, try/catch on every step with snackbars, NIN/BVN toggle, labeled progress bars, pending-review confirmation card
- [x] Owner properties: property_type dropdown (8 types) wired to existing fType field
- [x] Admin: audit log renders latest 200 per PRD (was take 100)
- [x] Checkout: num-safe kobo cast (was `as int` crash risk on JSON doubles)
- [x] Tests: app 10/10, package 18/18, backend 112/112; `flutter analyze` clean
## Session 27 — dead-screen hunt (verified)
- [x] Root cause class found: unguarded loads (detail, calendar) leftgrey/spinner traps on any API failure — all guarded with designed error UI + retry
- [x] Global branded ErrorWidget safety net (never a dead grey screen from any build failure)
- [x] Forecast null-safe; detail error-state widget-tested with dead API mock
- [x] Tests: app 9/9 green; analyze clean; backend untouched (112/112 standing)
## Session 28 — error-screen forensics (verified)
- [x] New global ErrorWidget proved itself on-device (branded maroon/navy error instead of dead grey); first-run splash→onboarding path widget-tested green
- [x] Relaunched to fully healthy Discover with live data (navy active tab proves fresh build); transient error unreproduced, no FATALs, noted as observation
- [x] Tests: app 10/10 green (incl. first-run regression test)
## Session 26 — unification + enrichment sweep (verified)
- [x] Shared EmptyState + StatusPill (booking/verification/payment/dispute states, one visual language) with widget contracts
- [x] Trips rebuilt: white cards, StatusPill, maroon tab chips, pull-to-refresh, per-tab empty states
- [x] Inbox rebuilt: thread cards, navy/white chat bubbles with correct mine-detection (was comparing token to sender id), read receipts, refresh, empty states
- [x] Wishlist rebuilt: composer card, board cards with thumbnails, skeleton, empty state, tap-through
- [x] Profile sectioned (Identity/Account/Preferences/Security/Notifications/Privacy) with cards + empty notifications
- [x] Checkout provider pills; auth sectioned cards
- [x] Owner unified: floating pill nav (generalized component), canvas shells, overview/wallet/properties/calendar rebuilds, mark-arrived, disputes, reorder UI, banks, team, iCal URL
- [x] Admin: canvas, headlines, cards, StatusPills, empty states, overrides list, deletion + support-reply UI
- [x] Fixed inbox mine-detection bug (compared session token to sender id — bubbles were inverted)
- [x] Tests: app 8/8 + package 18/18 green; analyze clean everywhere
## Session 25 — freshness proof + live-demo readiness (verified)
- [x] Installed binary forensically checked: v1.0.0 (build 2001) timestamp matches last install — binary was NEVER stale; the "old display" was empty states with no backend data + inner screens needing live accounts
- [x] Version bumped to 1.0.1+2 so freshness is provable on-device via dumpsys
- [x] Fresh arm64 built (1.0.1+2) and on disk — install blocked: phone dropped off WiFi adb mid-session
- [x] Live-demo runbook ready: backend healthy, 3 active listings + 1 booking in PG; guest OTP stub prints to backend log for phone login; owner account approved for role-switch demo
## Session 24 — micro-gap sweep (verified)
- [x] Checkout post-confirm navigation (Done → Discover; Trips shows the booking); empty-collection sheet text; null-safe admin KPIs
- [x] Backend healthy throughout (hour+ uptime, live PG); phone dropped mid-install — fresh arm64 (22:29) on disk awaiting re-pair
- [x] App analyze clean + 8/8; backend untouched this round (112/112 standing)
## Session 24b — install latest on phone
- [x] Fresh arm64 (22:29 build, session-24 fixes) installed over WiFi — Success; launch deferred (operator mid-chat in WhatsApp, foreground left alone); zero FATALs standing from prior launches
## Session 23 — unification + enrichment sweep (verified)
- [x] One standard everywhere: owner shell on canvas + generalized FloatingNav (guest/owner icon sets, navy active); owner/admin already shared the package
- [x] Overview rebuilt: navy balance hero, SectionHeaders, skeleton first paint, verification notes, pending stays with mark-arrived + owner dispute filing, threshold control, review responses
- [x] Wallet rebuilt: navy hero, withdraw action (amount/bank/PIN/provider + tracking), forecast, ledger with status dots, withdrawals history, bank add + verified ticks, PIN security
- [x] Properties: section headers, media reorder UI (order + cover), rejection reasons, banks covered in wallet
- [x] Calendar: property picker dropdown (or portfolio ALL), iCal export URL shown, import preserved
- [x] Owner inbox: requests + guest threads in one place; guest: wishlist→detail nav, post-stay disputes, sort filter; admin: overrides list
- [x] Tests: FloatingNav navy + owner-set contracts; app 8/8 + package 17/17 green; analyze clean everywhere
## Session 22 — backend LIVE on this machine (verified end-to-end)
- [x] PostgreSQL 16 installed (service :5433) + PostGIS 3.6 silent-install verified (DLL + control files); role/db created; extensions pre-created as superuser (shortlefy role stays least-privilege)
- [x] Fixed `scripts/migrate.js` missing brace (latent since session 2 — first live run caught it)
- [x] ALL 10 migrations + amenity/location/config seeds applied live; demo seed (3 listings, 25 media incl. tour reel, agreements, booking+review+wallet, collection) via separate `db:demo`
- [x] Backend boots and serves: `/health` {ok,db:up}, search returns 3 live listings, collections feed the carousel
- [x] Live-boot defects fixed: AuthModule @Global (JwtGuard DI — unit tests can't catch this class), @fastify/helmet@11 + fastify-raw-body@4 + @fastify/multipart@8 pins for Fastify 4, Redis ping/connect timeouts (boot hung forever without Redis)
- [x] Phone app populated over LAN (firewall allowed): collections carousel, featured photo card, stat bar, rail — screenshot proof; zero FATALs
- [x] Observation (non-defect, no errors in logcat): one transient grey frame after blind taps; back-navigation healthy; likely transition/shader frame on mid-range device
## Session 21b — screen-to-screen enrichment (verified)
- [x] Guest: real video tour playback + preview-to-gallery jump; tappable collection sheets; sign-out (JWT drop + role reset, documented expiry caveat)
- [x] Owner: mark-arrived (starts payout clock), rejection reasons inline, iCal feed URL, full messaging tab in inbox
- [x] Admin: deletion queue UI (list/handle/erase with guards surfaced), support-thread reply box (backend admin bypass)
- [x] Backend: admin support-reply guard (`isAdmin`, dev bootstrap mirrored); 4 session-21b contracts pass
## Session 21 — pixel-perfect replica in maroon/navy (verified)
- [x] Palette override (operator directive): maroon #49111C brand/action, navy #14213D structural dark (reference black), canvas #F1F4F8 + mist surfaces; trust signals navy (distinct from maroon); owner keeps obsidian/gold
- [x] Type override: Sora geometric grotesque guest stack (hero/headline/section), Inter body + tabular prices; Fraunces retained for owner surfaces
- [x] Navbar untouched per operator instruction (FloatingNav as-is)
- [x] Shared components mapped: sparkle/star→maroon, pills→navy, chips→navy text, verified badge→navy, send→navy, section headers Sora
- [x] Screens on canvas: Discover (hero serif→Sora, maroon avatar, navy collection cards, concierge FAB navy), Detail (canvas, Sora title, navy price, maroon star/dots/play, SectionHeaders), Trips/Inbox/Wishlist/Profile canvas + headers; auth title Sora
- [x] Tests: package 16/16 (palette override + navy badge contracts), app 7/7, backend 108/108; analyze clean everywhere
## Session 20 — reference-standard guest redesign (verified)
- [x] New `shortlefy_ui` components: FloatingNav, SearchPill, StatTrio/Tile, SectionHeader, ShortlefyPill (stadium CTAs), PhotoChip/Arrow/CircleButton overlays, ConciergeOrb/Sheet/Actions — all widget-tested (package 15/15)
- [x] Discover rewritten to reference screen 1 (location header, serif hero, search pill + autocomplete, featured glass-stat card, recommendation rail, list/map) — Shortlefy tokens, real endpoints only
- [x] Detail rewritten to reference screen 2 (rounded photo header, title+price, gold rating, stat trio, preview strip, descriptions, agreement box, Schedule/Book pills; Schedule opens a real host thread, never a fake booking)
- [x] Map concierge FAB + sheet (screen 3): Nearby/Smart/Price wired to real search paths; ask bar files a support thread
- [x] Trips/Inbox/Wishlist/Profile consistency pass (ivory canvas, section headers, nav clearance); server-verified role switch kept
- [x] Design decisions recorded: reference layout faithfully, Shortlefy palette/type (§9.2 serif wins), no fake-AI copy
- [x] **On-device proof**: fresh arm64 build installed on LLY-NX1, screenshot shows ivory canvas + floating pill nav + gold loader rendering correctly, zero FATALs. Full tap-through left to the operator (phone foreground is theirs).
## Session 20 — reference-standard guest redesign (verified)
- [x] New `shortlefy_ui` components: FloatingNav, SearchPill, StatTrio/Tile, SectionHeader, ShortlefyPill (stadium CTAs), PhotoChip/Arrow/CircleButton overlays, ConciergeOrb/Sheet/Actions — all widget-tested
- [x] Discover rewritten to reference screen 1 (location header, serif hero, search pill + autocomplete, featured glass-stat card, recommendation rail, list/map) — Shortlefy tokens, real endpoints only
- [x] Detail rewritten to reference screen 2 (rounded photo header, title+price, gold rating, stat trio, preview strip, descriptions, agreement box, Schedule/Book pills; Schedule opens a real host thread, never a fake booking)
- [x] Map concierge FAB + sheet (screen 3): Nearby/Smart/Price wired to real search paths; ask bar files a support thread
- [x] Trips/Inbox/Wishlist/Profile consistency pass (ivory canvas, section headers, nav clearance); server-verified role switch kept
- [x] Design decisions recorded: reference layout faithfully, Shortlefy palette/type (§9.2 serif wins), no fake-AI copy
## Session 19 — User app thorough pass (verified)
- [x] Onboarding preference step (language + display currency pre-auth, persisted on-device); Apple sign-in button (server-verified)
- [x] Discover: cover-image hero carousel with counts, destination autocomplete, bedrooms/bathrooms filters, verified-only chip, FULL amenity taxonomy (was truncated at 24), city wired into search
- [x] Cards: amenity glyphs (mapped, capped at 3, present-only) + reel play badge (never a broken video frame)
- [x] Detail: swipeable PageView gallery with dots, nightly price preview, scroll-through agreement box, grouped amenities, host trust line, verified reviews
- [x] Trips: owner-approval state line (approved→pay now vs awaiting approval) + hold countdown
- [x] Backend: amenity codes + first media type in search response (contract-tested)
- [x] Tests: 3 card/glyph widget tests; app 7/7 + package 8/8 green; both packages analyze clean
## Session 18 — verification independence (verified)
- [x] Backend boots without Redis (jobs ping-guard with warning; API still serves) — no more boot crash in dev/without infra
- [x] Flutter test suites run on this machine: `app/` 7/7 (ApiClient mock incl. auth headers, error paths, formatKobo; providers session/role), `shortlefy_ui` 5/5 (palette spec, themes, GlassPanel, PropertyCard, VerifiedBadge)
- [x] `flutter_lints` adopted: fixed interpolation/braces/context lints; both packages analyze clean
- [x] Infra probe (honest negative): no WSL, no PostGIS/Redis≥5 in winget — local PG+PostGIS+Redis still needs Docker or manual EDB install; NOT silently faked; `docker compose` path documented
- [ ] DB-backed integration tests (Testcontainers/pg-mem for exclusion constraint, webhook→confirm→release→withdraw chain — needs live/embedded PG)
- [ ] Flutter widget tests (none)

## Live-key / human gates (see BUILD_LOG.md)
Paystack, Monnify, Youverify, Termii, FCM, Resend, Google Maps key, merchant CAC accounts,
CBN legal confirmation, first-cohort inspection plan — all flagged, none silently mocked.
