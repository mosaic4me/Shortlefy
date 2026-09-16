-- Amenity taxonomy seed — Blueprint §7.6 (multi-select amenity_id on property)
INSERT INTO amenities (category, code, label, icon_key) VALUES
-- Utilities & Connectivity
('utilities','power_24h','24-hour electricity / generator backup','bolt'),
('utilities','prepaid_meter','Prepaid electricity meter (guest-funded)','meter'),
('utilities','power_included','Electricity included in rate','plug'),
('utilities','wifi','Wi-Fi','wifi'),
('utilities','dstv_cable','Cable / satellite TV','tv'),
('utilities','ac','Air conditioning','snowflake'),
('utilities','heater','Water heater / geyser','thermometer'),
('utilities','borehole','Borehole / steady water supply','droplet'),
-- Kitchen
('kitchen','full_kitchen','Full kitchen','chef'),
('kitchen','kitchenette','Kitchenette','counter'),
('kitchen','oven','Oven','oven'),
('kitchen','microwave','Microwave','microwave'),
('kitchen','dishwasher','Dishwasher','dishes'),
('kitchen','fridge','Refrigerator','fridge'),
('kitchen','gas_cooker','Gas cooker / induction cooker','flame'),
('kitchen','breakfast','Complimentary breakfast','croissant'),
-- Leisure & Recreation
('leisure','pool_shared','Swimming pool (shared)','pool'),
('leisure','pool_private','Swimming pool (private)','pool_private'),
('leisure','gym','Gym / fitness room','dumbbell'),
('leisure','console','Video game console','gamepad'),
('leisure','board_games','Board games','dice'),
('leisure','smart_tv','Smart TV / streaming apps','play'),
('leisure','balcony','Balcony / terrace','balcony'),
('leisure','bbq','BBQ / grill area','grill'),
-- Laundry & Comfort
('comfort','washer','Washing machine','washer'),
('comfort','dryer','Dryer','dryer'),
('comfort','ironing','Ironing facilities','iron'),
('comfort','housekeeping','Daily / scheduled housekeeping','sparkles'),
-- Views & Setting
('views','city_view','City view','buildings'),
('views','waterfront_view','Ocean / waterfront view','waves'),
('views','garden_view','Garden view','leaf'),
('views','pool_view','Pool view','eye'),
('views','gated_estate','Gated estate','gate'),
-- Safety & Access
('safety','security_24h','24-hour security','shield'),
('safety','cctv_common','CCTV (common areas only)','camera'),
('safety','smoke_detector','Smoke detector','alarm'),
('safety','first_aid','First-aid kit','cross'),
('safety','self_checkin','Self check-in (smart lock / keypad)','key')
ON CONFLICT (code) DO NOTHING;
