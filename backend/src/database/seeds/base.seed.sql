-- Lagos + Abuja launch coverage (§18 Phase 1 geo-limited)
INSERT INTO locations (city, neighborhood, state, country) VALUES
('Lagos','Lekki Phase 1','Lagos','NG'),
('Lagos','Victoria Island','Lagos','NG'),
('Lagos','Ikoyi','Lagos','NG'),
('Lagos','Ikeja GRA','Lagos','NG'),
('Lagos','Yaba','Lagos','NG'),
('Lagos','Surulere','Lagos','NG'),
('Lagos','Ajah','Lagos','NG'),
('Lagos','Ikorodu','Lagos','NG'),
('Abuja','Maitama','FCT','NG'),
('Abuja','Asokoro','FCT','NG'),
('Abuja','Wuse 2','FCT','NG'),
('Abuja','Gwarinpa','FCT','NG'),
('Abuja','Lekki-like Kubwa','FCT','NG'),
('Abuja','Garki','FCT','NG')
ON CONFLICT (city, neighborhood, state, country) DO NOTHING;

INSERT INTO platform_config (key, value) VALUES
('default_commission_percentage', '12'),
('default_service_fee_percentage', '5'),
('default_payout_delay_hours', '24'),
('default_reservation_hold_minutes', '120'),
('emergency_contact', '"Shortlefy Safety: 0700-SHORTLEFY (0700-746-783539)"'),
('support_contact', '"support@shortlefy.ng"')
ON CONFLICT (key) DO NOTHING;

INSERT INTO curated_collections (title, subtitle, display_order) VALUES
('Lagos Island Penthouses','Sky-high stays with waterfront views',1),
('Weekend Getaways Near Abuja','48-hour resets, fully verified',2),
('Verified & Instant Book','Confirmed in under 2 minutes',3)
ON CONFLICT DO NOTHING;
