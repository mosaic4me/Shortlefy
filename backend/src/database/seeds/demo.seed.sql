-- ============================================================
-- DEMO SEED — clearly-labeled showcase inventory for on-device demos.
-- NOT part of migrations; never runs in production. Re-runnable.
-- Images: picsum.photos stable seeds (real photos, not the actual units —
-- replace with verified photography before any public launch, §15.2).
-- Video: public-domain-style test reel (15s) so tour playback is demoable.
-- Auth note: OTP in stub mode prints to the backend console — read the code
-- there to complete phone login on the demo handset.
-- ============================================================

-- Demo guest (identity verified so pay-init gates pass in manual tests)
-- Prologue: wipe prior demo rows first (media/agreements carry no unique
-- constraint, so bare ON CONFLICT would duplicate on re-runs).
DELETE FROM reviews WHERE booking_id = '88888888-8888-8888-8888-888888888888';
DELETE FROM wallet_entries WHERE booking_id = '88888888-8888-8888-8888-888888888888';
DELETE FROM payment_transactions WHERE booking_id = '88888888-8888-8888-8888-888888888888';
DELETE FROM bookings WHERE id = '88888888-8888-8888-8888-888888888888';
DELETE FROM properties WHERE id IN ('55555555-5555-5555-5555-555555555555','66666666-6666-6666-6666-666666666666','77777777-7777-7777-7777-777777777777','a0000000-0000-0000-0000-000000000001','a0000000-0000-0000-0000-000000000002','a0000000-0000-0000-0000-000000000003','a0000000-0000-0000-0000-000000000004','a0000000-0000-0000-0000-000000000005','a0000000-0000-0000-0000-000000000006','a0000000-0000-0000-0000-000000000007');
DELETE FROM curated_collections WHERE id = '99999999-9999-9999-9999-999999999999';
INSERT INTO users (id, phone_number, email, full_name, identity_status, identity_provider, identity_reference)
VALUES ('11111111-1111-1111-1111-111111111111', '+2348012345678', 'guest@demo.shortlefy', 'Adaeze Demo', 'verified', 'youverify', 'demo_stub')
ON CONFLICT (id) DO NOTHING;

-- Demo owner user + approved profile + verified bank
INSERT INTO users (id, phone_number, email, full_name, identity_status, identity_provider, identity_reference)
VALUES ('22222222-2222-2222-2222-222222222222', '+2348098765432', 'owner@demo.shortlefy', 'Chidinma Demo', 'verified', 'youverify', 'demo_stub')
ON CONFLICT (id) DO NOTHING;

INSERT INTO owner_profiles (id, user_id, business_name, is_business, onboarding_status)
VALUES ('33333333-3333-3333-3333-333333333333', '22222222-2222-2222-2222-222222222222', 'Demo Stays Ltd', true, 'approved')
ON CONFLICT (id) DO NOTHING;

INSERT INTO owner_bank_accounts (id, owner_profile_id, bank_code, bank_name, account_number, resolved_account_name, is_verified, is_default)
VALUES ('44444444-4444-4444-4444-444444444444', '33333333-3333-3333-3333-333333333333', '058', 'GTBank', '0123456789', 'DEMO STAYS LTD', true, true)
ON CONFLICT (id) DO NOTHING;

UPDATE owner_profiles SET default_settlement_bank_id='44444444-4444-4444-4444-444444444444' WHERE id='33333333-3333-3333-3333-333333333333';

-- Three active Lagos listings (Lekki VI Ikoyi triangle, §18 Phase 1)
INSERT INTO properties (id, owner_profile_id, location_id, property_type, title, description, address_line, geo_point, bedroom_count, bathroom_count, max_guests, base_nightly_rate_kobo, weekend_nightly_rate_kobo, cleaning_fee_kobo, min_nights, booking_mode, payment_mode, cancellation_policy, status)
VALUES
('55555555-5555-5555-5555-555555555555', '33333333-3333-3333-3333-333333333333',
 (SELECT id FROM locations WHERE city='Lagos' AND neighborhood='Lekki Phase 1'),
 'apartment', 'Sunset Terrace 2-Bed', 'DEMO ONLY — bright 2-bed terrace with lagoon breeze, 5 min from Landmark beach.',
 'DEMO ADDRESS 14 Admiralty Way, Lekki Phase 1', ST_SetSRID(ST_MakePoint(3.4720, 6.4470),4326)::geography,
 2, 2, 4, 4500000, 5500000, 150000, 1, 'instant', 'full', 'moderate', 'active'),
('66666666-6666-6666-6666-666666666666', '33333333-3333-3333-3333-333333333333',
 (SELECT id FROM locations WHERE city='Lagos' AND neighborhood='Victoria Island'),
 'studio', 'Eko Atlantic Studio', 'DEMO ONLY — compact designer studio for business trips, 24/7 power and 100mbps wifi.',
 'DEMO ADDRESS 3 Ahmadu Bello Way, VI', ST_SetSRID(ST_MakePoint(3.4210, 6.4280),4326)::geography,
 1, 1, 2, 2800000, NULL, 100000, 1, 'instant', 'deposit', 'flexible', 'active'),
( '77777777-7777-7777-7777-777777777777', '33333333-3333-3333-3333-333333333333',
 (SELECT id FROM locations WHERE city='Lagos' AND neighborhood='Ikoyi'),
 'penthouse', 'Banana View Penthouse', 'DEMO ONLY — rooftop penthouse with 360° Ikoyi views and private cinema.',
 'DEMO ADDRESS 7 Ikoyi Crescent', ST_SetSRID(ST_MakePoint(3.4370, 6.4530),4326)::geography,
 4, 5, 8, 15000000, 18000000, 500000, 2, 'request', 'full', 'firm', 'active'),
('a0000000-0000-0000-0000-000000000001', '33333333-3333-3333-3333-333333333333',
 (SELECT id FROM locations WHERE city='Lagos' AND neighborhood='Yaba'),
 'apartment', 'Unilag View 3-Bed', 'DEMO ONLY — airy 3-bed for families and NYSC parents, 10 min from UNILAG gate.',
 'DEMO ADDRESS 21 Herbert Macaulay Way, Yaba', ST_SetSRID(ST_MakePoint(3.3790, 6.5090),4326)::geography,
 3, 2, 6, 3200000, 3800000, 120000, 1, 'instant', 'full', 'moderate', 'active'),
('a0000000-0000-0000-0000-000000000002', '33333333-3333-3333-3333-333333333333',
 (SELECT id FROM locations WHERE city='Lagos' AND neighborhood='Surulere'),
 'duplex', 'Surulere Family Duplex', 'DEMO ONLY — 4-bed duplex with boys quarter, ideal for relocations.',
 'DEMO ADDRESS 9 Adeniran Ogunsanya, Surulere', ST_SetSRID(ST_MakePoint(3.3490, 6.4970),4326)::geography,
 4, 3, 7, 5200000, 6000000, 200000, 2, 'request', 'deposit', 'moderate', 'active'),
('a0000000-0000-0000-0000-000000000003', '33333333-3333-3333-3333-333333333333',
 (SELECT id FROM locations WHERE city='Lagos' AND neighborhood='Ikeja GRA'),
 'studio', 'GRA Business Studio', 'DEMO ONLY — quiet studio minutes from the airport for layovers.',
 'DEMO ADDRESS 5 Opebi Link, Ikeja GRA', ST_SetSRID(ST_MakePoint(3.3510, 6.6010),4326)::geography,
 1, 1, 2, 2500000, NULL, 80000, 1, 'instant', 'full', 'flexible', 'active'),
('a0000000-0000-0000-0000-000000000004', '33333333-3333-3333-3333-333333333333',
 (SELECT id FROM locations WHERE city='Lagos' AND neighborhood='Ajah'),
 'apartment', 'Sangotedo 2-Bed', 'DEMO ONLY — new-build 2-bed in a serene gated estate near Shoprite Sangotedo.',
 'DEMO ADDRESS 2 Monastery Road, Ajah', ST_SetSRID(ST_MakePoint(3.5890, 6.4690),4326)::geography,
 2, 2, 4, 3000000, 3500000, 100000, 1, 'instant', 'full', 'flexible', 'active'),
('a0000000-0000-0000-0000-000000000005', '33333333-3333-3333-3333-333333333333',
 (SELECT id FROM locations WHERE city='Abuja' AND neighborhood='Wuse 2'),
 'apartment', 'Wuse 2 Diplomat Flat', 'DEMO ONLY — secure 3-bed in the heart of Wuse 2, walk to Banex.',
 'DEMO ADDRESS 44 Aminu Kano Crescent, Wuse 2', ST_SetSRID(ST_MakePoint(7.4600, 9.0620),4326)::geography,
 3, 3, 5, 4000000, 4800000, 150000, 1, 'instant', 'full', 'moderate', 'active'),
('a0000000-0000-0000-0000-000000000006', '33333333-3333-3333-3333-333333333333',
 (SELECT id FROM locations WHERE city='Abuja' AND neighborhood='Maitama'),
 'villa', 'Maitama Ambassador Villa', 'DEMO ONLY — 5-bed detached villa with pool and guards for delegations.',
 'DEMO ADDRESS 12 Usuma Street, Maitama', ST_SetSRID(ST_MakePoint(7.4940, 9.0830),4326)::geography,
 5, 5, 10, 20000000, 24000000, 800000, 3, 'request', 'deposit', 'firm', 'active'),
('a0000000-0000-0000-0000-000000000007', '33333333-3333-3333-3333-333333333333',
 (SELECT id FROM locations WHERE city='Abuja' AND neighborhood='Garki'),
 'studio', 'Garki Transit Studio', 'DEMO ONLY — budget studio near the parks for short hops.',
 'DEMO ADDRESS 8 Festival Road, Garki', ST_SetSRID(ST_MakePoint(7.4850, 9.0380),4326)::geography,
 1, 1, 2, 1800000, NULL, 50000, 1, 'instant', 'full', 'flexible', 'active')
ON CONFLICT (id) DO NOTHING;

-- 8 photos each (picsum stable seeds) + one 15s tour reel on the penthouse
INSERT INTO property_media (property_id, media_type, url, display_order, is_cover)
SELECT p.id, 'photo', 'https://picsum.photos/seed/shf-' || substring(p.id::text,1,4) || '-' || s.n || '/1200/800', s.n, s.n = 1
FROM (VALUES ('55555555-5555-5555-5555-555555555555'),('66666666-6666-6666-6666-666666666666'),('77777777-7777-7777-7777-777777777777'),('a0000000-0000-0000-0000-000000000001'),('a0000000-0000-0000-0000-000000000002'),('a0000000-0000-0000-0000-000000000003'),('a0000000-0000-0000-0000-000000000004'),('a0000000-0000-0000-0000-000000000005'),('a0000000-0000-0000-0000-000000000006'),('a0000000-0000-0000-0000-000000000007')) AS v(id)
JOIN properties p ON p.id = v.id::uuid
CROSS JOIN generate_series(1,8) AS s(n)
ON CONFLICT DO NOTHING;

INSERT INTO property_media (property_id, media_type, url, display_order, is_cover, duration_seconds)
VALUES ('77777777-7777-7777-7777-777777777777', 'video', 'https://storage.googleapis.com/gtv-videos-bucket/sample/ForBiggerEscapes.mp4', 9, false, 15)
ON CONFLICT DO NOTHING;

-- Amenities per property
INSERT INTO property_amenities (property_id, amenity_id)
SELECT '55555555-5555-5555-5555-555555555555', a.id FROM amenities a WHERE a.code IN ('power_24h','wifi','ac','full_kitchen','washer','pool_shared','security_24h','self_checkin')
ON CONFLICT DO NOTHING;
INSERT INTO property_amenities (property_id, amenity_id)
SELECT '66666666-6666-6666-6666-666666666666', a.id FROM amenities a WHERE a.code IN ('power_24h','wifi','ac','kitchenette','smart_tv','security_24h')
ON CONFLICT DO NOTHING;
INSERT INTO property_amenities (property_id, amenity_id)
SELECT '77777777-7777-7777-7777-777777777777', a.id FROM amenities a WHERE a.code IN ('power_24h','wifi','ac','full_kitchen','pool_private','gym','console','housekeeping','security_24h','self_checkin')
ON CONFLICT DO NOTHING;
INSERT INTO property_amenities (property_id, amenity_id)
SELECT 'a0000000-0000-0000-0000-000000000001', a.id FROM amenities a WHERE a.code IN ('power_24h','wifi','ac','full_kitchen','washer','pool_shared','security_24h')
ON CONFLICT DO NOTHING;
INSERT INTO property_amenities (property_id, amenity_id)
SELECT 'a0000000-0000-0000-0000-000000000002', a.id FROM amenities a WHERE a.code IN ('power_24h','wifi','ac','full_kitchen','pool_private','gym','security_24h','self_checkin')
ON CONFLICT DO NOTHING;
INSERT INTO property_amenities (property_id, amenity_id)
SELECT 'a0000000-0000-0000-0000-000000000003', a.id FROM amenities a WHERE a.code IN ('power_24h','wifi','ac','kitchenette','smart_tv','security_24h')
ON CONFLICT DO NOTHING;
INSERT INTO property_amenities (property_id, amenity_id)
SELECT 'a0000000-0000-0000-0000-000000000004', a.id FROM amenities a WHERE a.code IN ('power_24h','wifi','ac','full_kitchen','pool_private','gym','security_24h')
ON CONFLICT DO NOTHING;
INSERT INTO property_amenities (property_id, amenity_id)
SELECT 'a0000000-0000-0000-0000-000000000005', a.id FROM amenities a WHERE a.code IN ('power_24h','wifi','ac','full_kitchen','washer','pool_shared','gym','housekeeping','security_24h')
ON CONFLICT DO NOTHING;
INSERT INTO property_amenities (property_id, amenity_id)
SELECT 'a0000000-0000-0000-0000-000000000006', a.id FROM amenities a WHERE a.code IN ('power_24h','wifi','ac','full_kitchen','pool_private','gym','console','smart_tv','housekeeping','security_24h','self_checkin')
ON CONFLICT DO NOTHING;
INSERT INTO property_amenities (property_id, amenity_id)
SELECT 'a0000000-0000-0000-0000-000000000007', a.id FROM amenities a WHERE a.code IN ('power_24h','wifi','ac','kitchenette','smart_tv','security_24h')
ON CONFLICT DO NOTHING;

-- Bedrooms
INSERT INTO property_bedrooms (property_id, room_label, bed_type, ensuite) VALUES
('55555555-5555-5555-5555-555555555555','Master','king',true),
('55555555-5555-5555-5555-555555555555','Guest room','queen',false),
('66666666-6666-6666-6666-666666666666','Studio','queen',true),
('77777777-7777-7777-7777-777777777777','Master','king',true),
('77777777-7777-7777-7777-777777777777','Room 2','queen',true),
('77777777-7777-7777-7777-777777777777','Room 3','twin',false),
('77777777-7777-7777-7777-777777777777','Room 4','twin',false),
('a0000000-0000-0000-0000-000000000001','Master','king',true),
('a0000000-0000-0000-0000-000000000001','Room 2','queen',false),
('a0000000-0000-0000-0000-000000000001','Room 3','twin',false),
('a0000000-0000-0000-0000-000000000002','Master','king',true),
('a0000000-0000-0000-0000-000000000002','Room 2','queen',true),
('a0000000-0000-0000-0000-000000000002','Boys Qtr','single',false),
('a0000000-0000-0000-0000-000000000003','Studio','queen',true),
('a0000000-0000-0000-0000-000000000004','Master','king',true),
('a0000000-0000-0000-0000-000000000004','Guest room','queen',false),
('a0000000-0000-0000-0000-000000000005','Master','king',true),
('a0000000-0000-0000-0000-000000000005','Room 2','queen',true),
('a0000000-0000-0000-0000-000000000005','Room 3','twin',true),
('a0000000-0000-0000-0000-000000000006','Master','king',true),
('a0000000-0000-0000-0000-000000000006','Room 2','king',true),
('a0000000-0000-0000-0000-000000000006','Room 3','queen',true),
('a0000000-0000-0000-0000-000000000006','Room 4','twin',false),
('a0000000-0000-0000-0000-000000000006','Room 5','twin',false),
('a0000000-0000-0000-0000-000000000007','Studio','queen',true)
ON CONFLICT DO NOTHING;

-- Agreements (v1 active)
INSERT INTO property_agreements (property_id, check_in_time, check_out_time, house_rules, utility_terms, damage_deposit_kobo, custom_clauses)
VALUES
('55555555-5555-5555-5555-555555555555','14:00','12:00','[{"code":"no_smoking","label":"No smoking indoors"},{"code":"no_parties","label":"No parties or events"}]','DEMO: prepaid meter top-ups are guest-funded.','2000000','DEMO agreement — not legally binding.'),
('66666666-6666-6666-6666-666666666666','14:00','11:00','[{"code":"no_smoking","label":"No smoking indoors"}]','DEMO: electricity included up to 10 units/day.','1000000','DEMO agreement — not legally binding.'),
('77777777-7777-7777-7777-777777777777','15:00','12:00','[{"code":"no_smoking","label":"No smoking indoors"},{"code":"no_pets","label":"No pets"},{"code":"quiet_hours","label":"Quiet hours 22:00–07:00"}]','DEMO: generator 18:00–06:00, grid + inverter daytime.','5000000','DEMO agreement — not legally binding.'),
('a0000000-0000-0000-0000-000000000001','14:00','12:00','[{"code":"no_smoking","label":"No smoking indoors"}]','DEMO: included 8 units/day.','1500000','DEMO agreement — not legally binding.'),
('a0000000-0000-0000-0000-000000000002','14:00','12:00','[{"code":"no_parties","label":"No parties"},{"code":"quiet_hours","label":"Quiet hours 22:00–06:00"}]','DEMO: 24-hour power via estate.','2500000','DEMO agreement — not legally binding.'),
('a0000000-0000-0000-0000-000000000003','14:00','11:00','[{"code":"no_smoking","label":"No smoking indoors"}]','DEMO: electricity included.','800000','DEMO agreement — not legally binding.'),
('a0000000-0000-0000-0000-000000000004','14:00','12:00','[{"code":"no_smoking","label":"No smoking indoors"},{"code":"no_pets","label":"No pets"}]','DEMO: estate power + backup.','1200000','DEMO agreement — not legally binding.'),
('a0000000-0000-0000-0000-000000000005','14:00','12:00','[{"code":"no_smoking","label":"No smoking indoors"}]','DEMO: prepaid meter.','1800000','DEMO agreement — not legally binding.'),
('a0000000-0000-0000-0000-000000000006','15:00','12:00','[{"code":"no_smoking","label":"No smoking indoors"},{"code":"no_parties","label":"No parties or events"},{"code":"no_pets","label":"No pets"}]','DEMO: 24/7 power, pool maintenance inclusive.','6000000','DEMO agreement — not legally binding.'),
('a0000000-0000-0000-0000-000000000007','14:00','11:00','[{"code":"no_smoking","label":"No smoking indoors"}]','DEMO: included.','500000','DEMO agreement — not legally binding.')
ON CONFLICT DO NOTHING;

-- One completed past booking (drives Trips history + review + wallet demo)
INSERT INTO bookings (id, booking_code, property_id, guest_id, check_in_date, check_out_date, guest_count, nightly_rate_kobo, nights, cleaning_fee_kobo, service_fee_kobo, total_amount_kobo, commission_kobo, owner_payout_kobo, payment_mode, status, checked_in_at, checked_in_method, cancellation_policy_snapshot, agreement_id, created_at)
VALUES ('88888888-8888-8888-8888-888888888888', 'SHF-DEMO01',
 '55555555-5555-5555-5555-555555555555', '11111111-1111-1111-1111-111111111111',
 CURRENT_DATE - 10, CURRENT_DATE - 7, 2, 4500000, 3, 150000, 682500, 14332500, 1638000, 12012000,
 'full', 'completed', CURRENT_DATE - 10 + interval '15 hours', 'owner_manual', 'moderate',
 (SELECT id FROM property_agreements WHERE property_id='55555555-5555-5555-5555-555555555555' ORDER BY version DESC LIMIT 1),
 CURRENT_DATE - 12)
ON CONFLICT (id) DO NOTHING;

INSERT INTO agreement_acceptances (booking_id, agreement_id, guest_id, ip_address, pdf_url)
VALUES ('88888888-8888-8888-8888-888888888888',
 (SELECT id FROM property_agreements WHERE property_id='55555555-5555-5555-5555-555555555555' ORDER BY version DESC LIMIT 1),
 '11111111-1111-1111-1111-111111111111', '127.0.0.1', '/agreements/88888888-8888-8888-8888-888888888888.pdf')
ON CONFLICT DO NOTHING;

INSERT INTO payment_transactions (booking_id, provider, provider_reference, transaction_type, amount_kobo, status)
VALUES ('88888888-8888-8888-8888-888888888888', 'paystack', 'DEMO-REF-001', 'booking_full', 14332500, 'success')
ON CONFLICT (provider, provider_reference) DO NOTHING;

INSERT INTO wallet_entries (owner_profile_id, booking_id, entry_type, amount_kobo, status, available_at)
VALUES ('33333333-3333-3333-3333-333333333333', '88888888-8888-8888-8888-888888888888', 'credit', 12012000, 'available', now() - interval '1 day')
ON CONFLICT DO NOTHING;

INSERT INTO reviews (booking_id, property_id, guest_id, cleanliness, accuracy, communication, location_rating, value, overall_rating, comment)
VALUES ('88888888-8888-8888-8888-888888888888', '55555555-5555-5555-5555-555555555555', '11111111-1111-1111-1111-111111111111', 5, 5, 5, 4, 5, 4.80, 'DEMO review — spotless flat, host was responsive, would book again.')
ON CONFLICT (booking_id) DO NOTHING;

UPDATE properties SET review_count=1, average_rating=4.80 WHERE id='55555555-5555-5555-5555-555555555555';

-- Curated collection so the hero carousel populates
INSERT INTO curated_collections (id, title, subtitle, cover_image_url, display_order)
VALUES ('99999999-9999-9999-9999-999999999999', 'Lagos Island Icons', 'DEMO collection — verified icons', 'https://picsum.photos/seed/shf-collection/1200/600', 1)
ON CONFLICT (id) DO NOTHING;

INSERT INTO curated_collection_properties (collection_id, property_id, display_order) VALUES
('99999999-9999-9999-9999-999999999999', '55555555-5555-5555-5555-555555555555', 1),
('99999999-9999-9999-9999-999999999999', '66666666-6666-6666-6666-666666666666', 2),
('99999999-9999-9999-9999-999999999999', '77777777-7777-7777-7777-777777777777', 3),
('99999999-9999-9999-9999-999999999999', 'a0000000-0000-0000-0000-000000000001', 4),
('99999999-9999-9999-9999-999999999999', 'a0000000-0000-0000-0000-000000000002', 5),
('99999999-9999-9999-9999-999999999999', 'a0000000-0000-0000-0000-000000000003', 6),
('99999999-9999-9999-9999-999999999999', 'a0000000-0000-0000-0000-000000000004', 7),
('99999999-9999-9999-9999-999999999999', 'a0000000-0000-0000-0000-000000000005', 8),
('99999999-9999-9999-9999-999999999999', 'a0000000-0000-0000-0000-000000000006', 9),
('99999999-9999-9999-9999-999999999999', 'a0000000-0000-0000-0000-000000000007', 10)
ON CONFLICT DO NOTHING;
