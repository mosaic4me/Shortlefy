-- ============================================================
-- SHORTLEFY CORE SCHEMA — v1.0  (Blueprint §12, exact)
-- ============================================================
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS "postgis";
CREATE EXTENSION IF NOT EXISTS btree_gist;

-- ---------- USERS & IDENTITY ----------
CREATE TABLE users (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  phone_number VARCHAR(20) UNIQUE NOT NULL,
  email VARCHAR(255) UNIQUE,
  password_hash TEXT,
  full_name VARCHAR(150) NOT NULL,
  display_currency VARCHAR(3) NOT NULL DEFAULT 'NGN',
  identity_status VARCHAR(20) NOT NULL DEFAULT 'unverified'
    CHECK (identity_status IN ('unverified','pending','verified','rejected')),
  identity_provider VARCHAR(30),
  identity_reference VARCHAR(100),
  profile_photo_url TEXT,
  is_suspended BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE owner_profiles (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  business_name VARCHAR(150),
  is_business BOOLEAN NOT NULL DEFAULT FALSE,
  onboarding_status VARCHAR(20) NOT NULL DEFAULT 'pending_review'
    CHECK (onboarding_status IN ('pending_review','approved','rejected','suspended')),
  rejection_reason TEXT,
  default_settlement_bank_id UUID,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (user_id)
);

CREATE TABLE owner_bank_accounts (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  owner_profile_id UUID NOT NULL REFERENCES owner_profiles(id) ON DELETE CASCADE,
  bank_code VARCHAR(10) NOT NULL,
  bank_name VARCHAR(100) NOT NULL,
  account_number VARCHAR(20) NOT NULL,
  resolved_account_name VARCHAR(150) NOT NULL,
  is_verified BOOLEAN NOT NULL DEFAULT FALSE,
  is_default BOOLEAN NOT NULL DEFAULT FALSE,
  provider_recipient_code VARCHAR(100),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE owner_profiles
  ADD CONSTRAINT fk_default_bank FOREIGN KEY (default_settlement_bank_id)
  REFERENCES owner_bank_accounts(id);

-- OTP challenges (auth support table; blueprint §7.1 phone+OTP)
CREATE TABLE IF NOT EXISTS otp_challenges (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  phone_number VARCHAR(20) NOT NULL,
  code_hash TEXT NOT NULL,
  expires_at TIMESTAMPTZ NOT NULL,
  consumed_at TIMESTAMPTZ,
  attempt_count INT NOT NULL DEFAULT 0,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_otp_phone ON otp_challenges(phone_number);

-- ---------- LOCATIONS & PROPERTIES ----------
CREATE TABLE locations (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  city VARCHAR(100) NOT NULL,
  neighborhood VARCHAR(100),
  state VARCHAR(100) NOT NULL,
  country VARCHAR(2) NOT NULL DEFAULT 'NG',
  UNIQUE (city, neighborhood, state, country)
);

CREATE TABLE properties (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  owner_profile_id UUID NOT NULL REFERENCES owner_profiles(id) ON DELETE CASCADE,
  location_id UUID NOT NULL REFERENCES locations(id),
  property_type VARCHAR(30) NOT NULL
    CHECK (property_type IN ('apartment','studio','duplex','hotel_room','penthouse','villa')),
  title VARCHAR(150) NOT NULL,
  description TEXT NOT NULL,
  address_line TEXT NOT NULL,
  geo_point GEOGRAPHY(POINT, 4326) NOT NULL,
  bedroom_count SMALLINT NOT NULL DEFAULT 0,
  bathroom_count SMALLINT NOT NULL DEFAULT 0,
  max_guests SMALLINT NOT NULL,
  base_nightly_rate_kobo BIGINT NOT NULL,
  weekend_nightly_rate_kobo BIGINT,
  cleaning_fee_kobo BIGINT NOT NULL DEFAULT 0,
  min_nights SMALLINT NOT NULL DEFAULT 1,
  max_nights SMALLINT,
  advance_notice_hours SMALLINT NOT NULL DEFAULT 0,
  booking_mode VARCHAR(20) NOT NULL DEFAULT 'instant'
    CHECK (booking_mode IN ('instant','request')),
  payment_mode VARCHAR(20) NOT NULL DEFAULT 'full'
    CHECK (payment_mode IN ('full','deposit')),
  deposit_percentage SMALLINT CHECK (deposit_percentage BETWEEN 20 AND 50),
  balance_due_days_before SMALLINT DEFAULT 3,
  reservation_hold_minutes INT NOT NULL DEFAULT 120,
  cancellation_policy VARCHAR(20) NOT NULL DEFAULT 'moderate'
    CHECK (cancellation_policy IN ('flexible','moderate','firm')),
  status VARCHAR(20) NOT NULL DEFAULT 'draft'
    CHECK (status IN ('draft','pending_review','active','paused','rejected','archived')),
  rejection_reason TEXT,
  average_rating NUMERIC(3,2) DEFAULT 0,
  review_count INT NOT NULL DEFAULT 0,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_properties_location ON properties(location_id);
CREATE INDEX idx_properties_geo ON properties USING GIST(geo_point);
CREATE INDEX idx_properties_status ON properties(status) WHERE status = 'active';

CREATE TABLE property_managers (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  property_id UUID NOT NULL REFERENCES properties(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  permission_scope VARCHAR(20) NOT NULL DEFAULT 'calendar_only'
    CHECK (permission_scope IN ('calendar_only','full')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (property_id, user_id)
);

CREATE TABLE amenities (
  id SMALLSERIAL PRIMARY KEY,
  category VARCHAR(40) NOT NULL,
  code VARCHAR(60) UNIQUE NOT NULL,
  label VARCHAR(100) NOT NULL,
  icon_key VARCHAR(60) NOT NULL
);

CREATE TABLE property_amenities (
  property_id UUID NOT NULL REFERENCES properties(id) ON DELETE CASCADE,
  amenity_id SMALLINT NOT NULL REFERENCES amenities(id),
  PRIMARY KEY (property_id, amenity_id)
);

CREATE TABLE property_media (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  property_id UUID NOT NULL REFERENCES properties(id) ON DELETE CASCADE,
  media_type VARCHAR(10) NOT NULL CHECK (media_type IN ('photo','video')),
  url TEXT NOT NULL,
  display_order SMALLINT NOT NULL DEFAULT 0,
  is_cover BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE property_agreements (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  property_id UUID NOT NULL REFERENCES properties(id) ON DELETE CASCADE,
  version INT NOT NULL DEFAULT 1,
  check_in_time TIME NOT NULL,
  check_out_time TIME NOT NULL,
  house_rules JSONB NOT NULL DEFAULT '[]',
  utility_terms TEXT,
  damage_deposit_kobo BIGINT NOT NULL DEFAULT 0,
  custom_clauses TEXT,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE availability_blocks (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  property_id UUID NOT NULL REFERENCES properties(id) ON DELETE CASCADE,
  start_date DATE NOT NULL,
  end_date DATE NOT NULL,
  reason VARCHAR(30) DEFAULT 'owner_block'
    CHECK (reason IN ('owner_block','maintenance')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CHECK (end_date >= start_date)
);

-- ---------- BOOKINGS ----------
CREATE TABLE bookings (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  booking_code VARCHAR(12) UNIQUE NOT NULL,
  property_id UUID NOT NULL REFERENCES properties(id),
  guest_id UUID NOT NULL REFERENCES users(id),
  parent_booking_id UUID REFERENCES bookings(id),
  check_in_date DATE NOT NULL,
  check_out_date DATE NOT NULL,
  guest_count SMALLINT NOT NULL,
  nightly_rate_kobo BIGINT NOT NULL,
  nights SMALLINT NOT NULL,
  cleaning_fee_kobo BIGINT NOT NULL DEFAULT 0,
  service_fee_kobo BIGINT NOT NULL DEFAULT 0,
  total_amount_kobo BIGINT NOT NULL,
  commission_kobo BIGINT NOT NULL,
  owner_payout_kobo BIGINT NOT NULL,
  payment_mode VARCHAR(20) NOT NULL,
  deposit_amount_kobo BIGINT,
  balance_due_at TIMESTAMPTZ,
  status VARCHAR(30) NOT NULL DEFAULT 'reserved_unpaid'
    CHECK (status IN (
      'reserved_unpaid','pending_payment_confirmation','confirmed',
      'checked_in','completed','cancelled_by_guest','cancelled_by_owner',
      'expired','disputed'
    )),
  reservation_expires_at TIMESTAMPTZ,
  checked_in_at TIMESTAMPTZ,
  checked_in_method VARCHAR(20) CHECK (checked_in_method IN ('guest_geofence','owner_manual','support_manual')),
  cancellation_policy_snapshot VARCHAR(20) NOT NULL,
  agreement_id UUID NOT NULL REFERENCES property_agreements(id),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_bookings_property_dates ON bookings(property_id, check_in_date, check_out_date);
CREATE INDEX idx_bookings_guest ON bookings(guest_id);
CREATE INDEX idx_bookings_status ON bookings(status);

-- Prevent double-booking at the database level, not just application logic
ALTER TABLE bookings ADD COLUMN date_range daterange
  GENERATED ALWAYS AS (daterange(check_in_date, check_out_date, '[)')) STORED;
ALTER TABLE bookings ADD CONSTRAINT no_overlapping_confirmed_bookings
  EXCLUDE USING gist (
    property_id WITH =,
    date_range WITH &&
  ) WHERE (status IN ('confirmed','checked_in','pending_payment_confirmation','reserved_unpaid'));

CREATE TABLE agreement_acceptances (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  booking_id UUID NOT NULL REFERENCES bookings(id) ON DELETE CASCADE,
  agreement_id UUID NOT NULL REFERENCES property_agreements(id),
  guest_id UUID NOT NULL REFERENCES users(id),
  accepted_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  ip_address INET,
  pdf_url TEXT
);

-- ---------- PAYMENTS & WALLET ----------
CREATE TABLE payment_transactions (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  booking_id UUID NOT NULL REFERENCES bookings(id),
  provider VARCHAR(20) NOT NULL CHECK (provider IN ('paystack','monnify')),
  provider_reference VARCHAR(150) NOT NULL,
  transaction_type VARCHAR(20) NOT NULL CHECK (transaction_type IN ('booking_full','booking_deposit','booking_balance')),
  amount_kobo BIGINT NOT NULL,
  status VARCHAR(20) NOT NULL DEFAULT 'initiated'
    CHECK (status IN ('initiated','success','failed','reversed')),
  webhook_received_at TIMESTAMPTZ,
  raw_payload JSONB,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (provider, provider_reference)
);

CREATE TABLE wallet_entries (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  owner_profile_id UUID NOT NULL REFERENCES owner_profiles(id),
  booking_id UUID REFERENCES bookings(id),
  entry_type VARCHAR(20) NOT NULL CHECK (entry_type IN ('credit','withdrawal','adjustment','reversal')),
  amount_kobo BIGINT NOT NULL,
  status VARCHAR(20) NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending','available','held','withdrawn','reversed')),
  available_at TIMESTAMPTZ,
  held_reason TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_wallet_owner_status ON wallet_entries(owner_profile_id, status);

CREATE TABLE withdrawals (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  owner_profile_id UUID NOT NULL REFERENCES owner_profiles(id),
  bank_account_id UUID NOT NULL REFERENCES owner_bank_accounts(id),
  amount_kobo BIGINT NOT NULL,
  provider VARCHAR(20) NOT NULL CHECK (provider IN ('paystack','monnify')),
  provider_transfer_code VARCHAR(150),
  idempotency_key VARCHAR(100) UNIQUE NOT NULL,
  status VARCHAR(20) NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending','success','failed')),
  failure_reason TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  completed_at TIMESTAMPTZ
);

-- ---------- DISPUTES, REVIEWS, MESSAGING ----------
CREATE TABLE disputes (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  booking_id UUID NOT NULL REFERENCES bookings(id),
  raised_by VARCHAR(20) NOT NULL CHECK (raised_by IN ('guest','owner','system')),
  category VARCHAR(40) NOT NULL,
  description TEXT NOT NULL,
  status VARCHAR(20) NOT NULL DEFAULT 'open'
    CHECK (status IN ('open','under_review','resolved','escalated')),
  resolution TEXT,
  resolved_by_admin_id UUID REFERENCES users(id),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  resolved_at TIMESTAMPTZ
);

CREATE TABLE reviews (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  booking_id UUID NOT NULL UNIQUE REFERENCES bookings(id),
  property_id UUID NOT NULL REFERENCES properties(id),
  guest_id UUID NOT NULL REFERENCES users(id),
  cleanliness SMALLINT CHECK (cleanliness BETWEEN 1 AND 5),
  accuracy SMALLINT CHECK (accuracy BETWEEN 1 AND 5),
  communication SMALLINT CHECK (communication BETWEEN 1 AND 5),
  location_rating SMALLINT CHECK (location_rating BETWEEN 1 AND 5),
  value SMALLINT CHECK (value BETWEEN 1 AND 5),
  overall_rating NUMERIC(3,2) NOT NULL,
  comment TEXT,
  owner_response TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE conversations (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  booking_id UUID REFERENCES bookings(id),
  guest_id UUID NOT NULL REFERENCES users(id),
  owner_profile_id UUID NOT NULL REFERENCES owner_profiles(id),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE messages (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  conversation_id UUID NOT NULL REFERENCES conversations(id) ON DELETE CASCADE,
  sender_id UUID NOT NULL REFERENCES users(id),
  body TEXT,
  attachment_url TEXT,
  read_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE notifications (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  channel VARCHAR(20) NOT NULL CHECK (channel IN ('push','email','sms','in_app')),
  event VARCHAR(60) NOT NULL,
  title VARCHAR(150) NOT NULL,
  body TEXT,
  data JSONB,
  status VARCHAR(20) NOT NULL DEFAULT 'queued' CHECK (status IN ('queued','queued_stub','sent','failed')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_notifications_user ON notifications(user_id);

-- ---------- ADMIN & PLATFORM CONFIG ----------
CREATE TABLE platform_config (
  key VARCHAR(60) PRIMARY KEY,
  value JSONB NOT NULL,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE owner_commission_overrides (
  owner_profile_id UUID PRIMARY KEY REFERENCES owner_profiles(id),
  commission_percentage NUMERIC(5,2) NOT NULL,
  reason VARCHAR(150),
  expires_at TIMESTAMPTZ
);

CREATE TABLE curated_collections (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  title VARCHAR(120) NOT NULL,
  subtitle VARCHAR(200),
  cover_image_url TEXT,
  display_order SMALLINT NOT NULL DEFAULT 0,
  is_active BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE TABLE curated_collection_properties (
  collection_id UUID NOT NULL REFERENCES curated_collections(id) ON DELETE CASCADE,
  property_id UUID NOT NULL REFERENCES properties(id) ON DELETE CASCADE,
  display_order SMALLINT NOT NULL DEFAULT 0,
  PRIMARY KEY (collection_id, property_id)
);

CREATE TABLE admin_audit_log (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  admin_user_id UUID NOT NULL REFERENCES users(id),
  action VARCHAR(100) NOT NULL,
  target_table VARCHAR(60),
  target_id UUID,
  metadata JSONB,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
