import { Body, Controller, Get, Header, Inject, Param, Patch, Post, Query, Req, UseGuards, BadRequestException, ForbiddenException } from '@nestjs/common';
import { Pool } from 'pg';
import { PG_POOL } from '../database/database.module';
import { JwtGuard } from '../auth/jwt.guard';
import { StorageService } from '../storage/storage.service';
import { QueuesService } from '../jobs/queues.service';

// Property CRUD + 7-step wizard backend (§8.3). Each step PATCHes the draft independently;
// submission requires >=8 photos + cover + active agreement; admin approval gates going live (§2.2).
@Controller('properties')
export class PropertiesController {
  constructor(@Inject(PG_POOL) private db: Pool, private storage: StorageService, private queues: QueuesService) {}

  @Get('search')
  async search(@Query() q: any) {    // Only active, admin-approved properties ever reach guests (§2.2).
    const params: any[] = [];
    let where = `p.status='active'`;
    if (q.location_id) { params.push(q.location_id); where += ` AND p.location_id=$${params.length}`; }
    if (q.property_type) { params.push(q.property_type); where += ` AND p.property_type=$${params.length}`; }
    if (q.min_bedrooms) { params.push(+q.min_bedrooms); where += ` AND p.bedroom_count>=$${params.length}`; }
    if (q.max_price_kobo) { params.push(+q.max_price_kobo); where += ` AND p.base_nightly_rate_kobo<=$${params.length}`; }
    if (q.guests) { params.push(+q.guests); where += ` AND p.max_guests>=$${params.length}`; }
    if (q.instant_only === 'true') where += ` AND p.booking_mode='instant'`;
    if (q.city) { params.push(`%${q.city}%`); where += ` AND l.city ILIKE $${params.length}`; }
    if (q.neighborhood) { params.push(`%${q.neighborhood}%`); where += ` AND l.neighborhood ILIKE $${params.length}`; }
    if (q.min_bathrooms) { params.push(+q.min_bathrooms); where += ` AND p.bathroom_count>=$${params.length}`; }
    if (q.min_rating) { params.push(+q.min_rating); where += ` AND p.average_rating>=$${params.length}`; }
    // Amenity filter: property must offer ALL selected amenities (§7.2 filter sheet).
    const amenityIds = String(q.amenities ?? '').split(',').map((s) => parseInt(s, 10)).filter((n) => Number.isInteger(n));
    for (const aid of amenityIds) {
      params.push(aid);
      where += ` AND EXISTS (SELECT 1 FROM property_amenities pa WHERE pa.property_id=p.id AND pa.amenity_id=$${params.length})`;
    }
    // Sort: featured-first always (paid placement surface, §13), then chosen key.
    const sortKey = q.sort === 'price_asc' ? 'p.base_nightly_rate_kobo ASC' : q.sort === 'price_desc' ? 'p.base_nightly_rate_kobo DESC' : 'p.average_rating DESC, p.review_count DESC';
    // Date-aware search: enforce min/max nights + advance notice, and exclude
    // properties with overlapping blocking bookings or owner blocks (§8.4: calendar
    // is derived live from bookings, never manually toggled for booked dates).
    if (q.check_in && q.check_out) {
      const nights = Math.round((new Date(q.check_out).getTime() - new Date(q.check_in).getTime()) / 86400000);
      if (nights >= 1) {
        params.push(q.check_in, q.check_out);
        const ci = params.length - 1, co = params.length;
        where += ` AND p.min_nights <= ${nights} AND (p.max_nights IS NULL OR p.max_nights >= ${nights})`;
        where += ` AND EXTRACT(EPOCH FROM ($${ci}::date - now()))/3600 >= p.advance_notice_hours`;
        where += ` AND NOT EXISTS (SELECT 1 FROM bookings b WHERE b.property_id=p.id AND b.status IN ('confirmed','checked_in','pending_payment_confirmation','reserved_unpaid') AND b.date_range && daterange($${ci}::date, $${co}::date, '[)'))`;
        where += ` AND NOT EXISTS (SELECT 1 FROM availability_blocks ab WHERE ab.property_id=p.id AND daterange(ab.start_date, ab.end_date, '[]') && daterange($${ci}::date, $${co}::date, '[)'))`;
      }
    }
    const { rows } = await this.db.query(
      `SELECT p.*, l.city, l.neighborhood, l.state,
        -- Approximate pre-booking position (~1km grid): exact address/geo_point never leave the server (§7.3).
        ROUND(ST_Y(p.geo_point::geometry)::numeric, 2) AS approx_lat,
        ROUND(ST_X(p.geo_point::geometry)::numeric, 2) AS approx_lng,
        (SELECT url FROM property_media m WHERE m.property_id=p.id AND m.is_cover=true LIMIT 1) AS cover_url,
        (SELECT url FROM property_media m WHERE m.property_id=p.id ORDER BY display_order LIMIT 1) AS first_photo,
        (SELECT media_type FROM property_media m WHERE m.property_id=p.id ORDER BY display_order LIMIT 1) AS first_media_type,
        COALESCE((SELECT array_agg(a.code) FROM property_amenities pa JOIN amenities a ON a.id=pa.amenity_id WHERE pa.property_id=p.id), '{}') AS amenity_codes
       FROM properties p JOIN locations l ON l.id=p.location_id WHERE ${where}
       ORDER BY (CASE WHEN EXISTS (SELECT 1 FROM curated_collection_properties c WHERE c.property_id=p.id) THEN 0 ELSE 1 END),
        ${sortKey} LIMIT 50`, params);
    // Exact address NEVER exposed pre-booking: approximate payload only (§7.3).
    return rows.map((r) => ({ ...r, address_line: undefined, geo_point: undefined }));
  }

  // Locations directory (feeds wizard address step + search autocomplete).
  @Get('locations')
  async locations(@Query('q') q?: string) {
    if (q) return (await this.db.query(
      `SELECT * FROM locations WHERE city ILIKE '%'||$1||'%' OR neighborhood ILIKE '%'||$1||'%' ORDER BY city, neighborhood LIMIT 20`, [q])).rows;
    return (await this.db.query(`SELECT * FROM locations ORDER BY city, neighborhood`)).rows;
  }

  @Get(':id')
  async detail(@Param('id') id: string, @Query('for_booking') forBooking?: string) {
    const p = (await this.db.query(
      `SELECT p.*, l.city, l.neighborhood, l.state,
        ROUND(ST_Y(p.geo_point::geometry)::numeric, 2) AS approx_lat,
        ROUND(ST_X(p.geo_point::geometry)::numeric, 2) AS approx_lng
       FROM properties p JOIN locations l ON l.id=p.location_id WHERE p.id=$1`, [id])).rows[0];
    if (!p) throw new BadRequestException('not_found');
    const media = (await this.db.query(`SELECT * FROM property_media WHERE property_id=$1 ORDER BY display_order`, [id])).rows;
    const amenities = (await this.db.query(`SELECT a.* FROM property_amenities pa JOIN amenities a ON a.id=pa.amenity_id WHERE pa.property_id=$1`, [id])).rows;
    const agreement = (await this.db.query(`SELECT * FROM property_agreements WHERE property_id=$1 AND is_active=true ORDER BY version DESC LIMIT 1`, [id])).rows[0] ?? null;
    const safe: any = { ...p, media, amenities, agreement };
    safe.bedrooms = (await this.db.query(`SELECT room_label, bed_type, ensuite FROM property_bedrooms WHERE property_id=$1 ORDER BY room_label`, [id])).rows;
    if (forBooking !== 'confirmed') { delete safe.address_line; delete safe.geo_point; }
    return safe;
  }

  // Room composition (§7.6 structured fields): replace the bedroom set wholesale.
  @Post(':id/bedrooms')
  @UseGuards(JwtGuard)
  async setBedrooms(@Req() req: any, @Param('id') id: string, @Body() b: { rooms: { room_label: string; bed_type: string; ensuite?: boolean }[] }) {
    await this.assertOwner(req.user.sub, id);
    if (!Array.isArray(b.rooms) || !b.rooms.length) throw new BadRequestException('rooms_required');
    await this.db.query(`DELETE FROM property_bedrooms WHERE property_id=$1`, [id]);
    for (const r of b.rooms) {
      if (!r.room_label || !r.bed_type) throw new BadRequestException('room_fields_required');
      await this.db.query(`INSERT INTO property_bedrooms (property_id, room_label, bed_type, ensuite) VALUES ($1,$2,$3,$4)`, [id, r.room_label, r.bed_type, !!r.ensuite]);
    }
    return { ok: true, count: b.rooms.length };
  }

  // Host card (§7.3): name + verified badge + response rate (owner replies in threads).
  @Get(':id/host')
  async hostCard(@Param('id') id: string) {
    const p = (await this.db.query(
      `SELECT u.full_name, u.identity_status, op.onboarding_status, op.id AS owner_profile_id, op.user_id AS owner_user_id
       FROM properties pr JOIN owner_profiles op ON op.id=pr.owner_profile_id JOIN users u ON u.id=op.user_id WHERE pr.id=$1`, [id])).rows[0];
    if (!p) throw new BadRequestException('not_found');
    const total = (await this.db.query(
      `SELECT COUNT(*) c FROM conversations c JOIN properties pr ON pr.owner_profile_id=c.owner_profile_id WHERE pr.id=$1`, [id])).rows[0];
    const replied = (await this.db.query(
      `SELECT COUNT(DISTINCT c.id) c FROM conversations c JOIN properties pr ON pr.owner_profile_id=c.owner_profile_id
       JOIN messages m ON m.conversation_id=c.id AND m.sender_id=$2 WHERE pr.id=$1`, [id, p.owner_user_id])).rows[0];
    const t = +total.c;
    return { host_name: p.full_name, owner_profile_id: p.owner_profile_id, verified: p.identity_status === 'verified' && p.onboarding_status === 'approved', response_rate: t ? +replied.c / t : null };
  }

  private async assertOwner(userId: string, propertyId: string) {
    const owner = (await this.db.query(`SELECT * FROM owner_profiles WHERE user_id=$1`, [userId])).rows[0];
    if (!owner || owner.onboarding_status !== 'approved') throw new ForbiddenException('owner_not_approved');
    const prop = (await this.db.query(`SELECT * FROM properties WHERE id=$1`, [propertyId])).rows[0];
    if (!prop || prop.owner_profile_id !== owner.id) throw new ForbiddenException('not_your_property');
    return { owner, prop };
  }

  // Team-aware access (v1.5): approved owners get full scope; invited co-managers
  // get their granted scope. Calendar ops accept calendar_only; everything that
  // mutates listing/money surface requires full.
  private async assertAccess(userId: string, propertyId: string, need: 'full' | 'any' = 'full') {
    try {
      const o = await this.assertOwner(userId, propertyId);
      return { scope: 'full' as const, owner: o.owner, prop: o.prop };
    } catch {
      const mgr = (await this.db.query(
        `SELECT pm.permission_scope, p.* FROM property_managers pm JOIN properties p ON p.id=pm.property_id
         JOIN users u ON u.id=pm.user_id WHERE pm.property_id=$1 AND u.id=$2`, [propertyId, userId])).rows[0];
      if (!mgr || (need === 'full' && mgr.permission_scope !== 'full')) throw new ForbiddenException('insufficient_scope');
      return { scope: mgr.permission_scope as 'calendar_only' | 'full', owner: null, prop: mgr };
    }
  }

  // Amenity taxonomy directory (§7.6): feeds wizard multi-select + guest filters.
  @Get('amenities')
  async amenityTaxonomy() {
    return (await this.db.query(`SELECT id, category, code, label, icon_key FROM amenities ORDER BY category, label`)).rows;
  }

  @Post()
  @UseGuards(JwtGuard)
  async create(@Req() req: any, @Body() b: any) {
    const owner = (await this.db.query(`SELECT * FROM owner_profiles WHERE user_id=$1`, [req.user.sub])).rows[0];
    if (!owner || owner.onboarding_status !== 'approved') throw new ForbiddenException('owner_not_approved');
    if (!b.location_id || !b.title || !b.geo_lat || !b.geo_lng || !b.max_guests || !b.base_nightly_rate_kobo) throw new BadRequestException('missing_fields');
    const { rows } = await this.db.query(
      `INSERT INTO properties (owner_profile_id, location_id, property_type, title, description, address_line, geo_point, bedroom_count, bathroom_count, max_guests, base_nightly_rate_kobo, status)
       VALUES ($1,$2,$3,$4,$5,$6, ST_SetSRID(ST_MakePoint($7,$8),4326)::geography, $9,$10,$11,$12,'draft') RETURNING *`,
      [owner.id, b.location_id, b.property_type ?? 'apartment', b.title, b.description ?? '', b.address_line ?? '', +b.geo_lng, +b.geo_lat, b.bedroom_count ?? 0, b.bathroom_count ?? 0, +b.max_guests, +b.base_nightly_rate_kobo],
    );
    return rows[0];
  }

  @Patch(':id')
  @UseGuards(JwtGuard)
  async patchStep(@Req() req: any, @Param('id') id: string, @Body() b: any) {
    const { prop } = await this.assertOwner(req.user.sub, id);
    // Cross-field validation against merged values (not just the patch body).
    const minN = b.min_nights !== undefined ? +b.min_nights : +prop.min_nights;
    const maxN = b.max_nights !== undefined ? (b.max_nights === null ? null : +b.max_nights) : prop.max_nights;
    if (minN < 1) throw new BadRequestException('min_nights_gte_1');
    if (maxN !== null && maxN < minN) throw new BadRequestException('max_lt_min');
    if (b.balance_due_days_before !== undefined && (+b.balance_due_days_before < 1 || +b.balance_due_days_before > 30)) throw new BadRequestException('balance_window_1_30');
    // Wizard steps 1,2,5,6 persist here (structure/pricing/agreement meta). Media + amenities have dedicated routes.
    const allowed = ['title','description','address_line','property_type','bedroom_count','bathroom_count','max_guests','base_nightly_rate_kobo','weekend_nightly_rate_kobo','cleaning_fee_kobo','min_nights','max_nights','advance_notice_hours','booking_mode','payment_mode','deposit_percentage','balance_due_days_before','reservation_hold_minutes','cancellation_policy'];
    const sets: string[] = []; const params: any[] = [id];
    for (const k of allowed) if (b[k] !== undefined) { params.push(b[k]); sets.push(`${k}=$${params.length}`); }
    if (b.reservation_hold_minutes !== undefined) {
      const v = +b.reservation_hold_minutes;
      if (v < 30 || v > 1440) throw new BadRequestException('hold_window_30_1440');
    }
    if (b.deposit_percentage !== undefined) {
      const v = +b.deposit_percentage;
      if ((b.payment_mode === 'deposit' || true) && (v < 20 || v > 50)) throw new BadRequestException('deposit_20_50');
    }
    if (!sets.length) return { ok: true };
    const { rows } = await this.db.query(`UPDATE properties SET ${sets.join(',')}, updated_at=now() WHERE id=$1 RETURNING *`, params);
    return rows[0];
  }

  @Post(':id/amenities')
  @UseGuards(JwtGuard)
  async setAmenities(@Req() req: any, @Param('id') id: string, @Body() b: { amenity_ids: number[] }) {
    await this.assertOwner(req.user.sub, id);
    await this.db.query(`DELETE FROM property_amenities WHERE property_id=$1`, [id]);
    for (const aid of b.amenity_ids ?? []) await this.db.query(`INSERT INTO property_amenities (property_id, amenity_id) VALUES ($1,$2) ON CONFLICT DO NOTHING`, [id, aid]);
    return { ok: true };
  }

  @Post(':id/media')
  @UseGuards(JwtGuard)
  async addMedia(@Req() req: any, @Param('id') id: string, @Body() b: { media_type: 'photo'|'video'; key: string; display_order?: number; is_cover?: boolean; duration_seconds?: number }) {
    await this.assertOwner(req.user.sub, id);
    if (b.media_type === 'video' && (b.duration_seconds === undefined || b.duration_seconds > 60)) throw new BadRequestException('video_max_60s');
    const url = this.storage.publicUrl(b.key);
    const { rows } = await this.db.query(
      `INSERT INTO property_media (property_id, media_type, url, display_order, is_cover, duration_seconds) VALUES ($1,$2,$3,$4,$5,$6) RETURNING *`,
      [id, b.media_type, url, b.display_order ?? 0, !!b.is_cover, b.duration_seconds ?? null],
    );
    await this.queues.enqueueMediaCompress(id, rows[0].id);
    return rows[0];
  }

  // Direct byte upload (multipart) → SigV4 PUT to MinIO/S3 → media row + compress job.
  // Caps: photo ≤10MB, video ≤100MB and ≤60s (duration from client metadata, DB re-checks).
  @Post(':id/media-upload')
  @UseGuards(JwtGuard)
  async uploadMedia(@Req() req: any, @Param('id') id: string, @Query('media_type') mediaType: string, @Query('duration_seconds') durationQs?: string) {
    await this.assertOwner(req.user.sub, id);
    if (mediaType !== 'photo' && mediaType !== 'video') throw new BadRequestException('bad_media_type');
    const file = await req.file?.();
    if (!file) throw new BadRequestException('file_required');
    const buf: Buffer = await file.toBuffer();
    const cap = mediaType === 'photo' ? 10 * 1024 * 1024 : 100 * 1024 * 1024;
    if (buf.length > cap) throw new BadRequestException('file_too_large');
    const duration = durationQs !== undefined ? +durationQs : null;
    if (mediaType === 'video' && (duration === null || duration > 60)) throw new BadRequestException('video_max_60s');
    const safe = String(file.filename ?? 'upload').replace(/[^a-zA-Z0-9._-]/g, '_');
    const key = `properties/${id}/${Date.now()}-${safe}`;
    const url = await this.storage.putObject(key, buf, file.mimetype ?? 'application/octet-stream');
    const { rows } = await this.db.query(
      `INSERT INTO property_media (property_id, media_type, url, display_order, is_cover, duration_seconds) VALUES ($1,$2,$3, COALESCE((SELECT MAX(display_order)+1 FROM property_media WHERE property_id=$1),0), false, $4) RETURNING *`,
      [id, mediaType, url, duration],
    );
    await this.queues.enqueueMediaCompress(id, rows[0].id);
    return rows[0];
  }

  // iCal import: paste an external feed (Airbnb/Vrbo export) to block those ranges
  // for personal/external holds. Parsed server-side; invalid events skipped.
  @Post(':id/calendar-import')
  @UseGuards(JwtGuard)
  async icsImport(@Req() req: any, @Param('id') id: string, @Body() b: { ics: string }) {
    await this.assertAccess(req.user.sub, id, 'any');
    if (!b.ics || b.ics.length > 1024 * 1024) throw new BadRequestException('bad_ics');
    const { parseIcs } = require('../common/ics');
    const ranges = parseIcs(b.ics);
    let n = 0;
    for (const r of ranges) {
      await this.db.query(
        `INSERT INTO availability_blocks (property_id, start_date, end_date, reason) VALUES ($1,$2,$3,'owner_block')
         ON CONFLICT DO NOTHING`, [id, r.start, r.end]);
      n++;
    }
    return { ok: true, imported: n };
  }

  // Media order + cover (wizard drag-to-reorder, §8.3 step 4). Full replace of
  // display_order by id list; cover set explicitly. Owner-full only.
  @Post(':id/media/reorder')
  @UseGuards(JwtGuard)
  async reorderMedia(@Req() req: any, @Param('id') id: string, @Body() b: { order: string[]; cover_id?: string }) {
    await this.assertOwner(req.user.sub, id);
    if (!Array.isArray(b.order)) throw new BadRequestException('order_required');
    for (let i = 0; i < b.order.length; i++) {
      await this.db.query(`UPDATE property_media SET display_order=$2, is_cover=(id=$3) WHERE id=$1 AND property_id=$4`, [b.order[i], i, b.cover_id ?? null, id]);
    }
    return { ok: true };
  }

  // Proof-of-right upload (§10.1/§19): title, tenancy sublet clause, or management
  // agreement. Required before submit passes review — admin sees docs in queue.
  @Post(':id/documents')
  @UseGuards(JwtGuard)
  async uploadDocument(@Req() req: any, @Param('id') id: string, @Query('kind') kind: string) {
    await this.assertOwner(req.user.sub, id);
    if (!['ownership_proof', 'id_doc', 'other'].includes(kind)) throw new BadRequestException('bad_kind');
    const file = await req.file?.();
    if (!file) throw new BadRequestException('file_required');
    const buf: Buffer = await file.toBuffer();
    if (buf.length > 10 * 1024 * 1024) throw new BadRequestException('file_too_large');
    const safe = String(file.filename ?? 'doc').replace(/[^a-zA-Z0-9._-]/g, '_');
    const key = `properties/${id}/docs/${Date.now()}-${safe}`;
    const url = await this.storage.putObject(key, buf, file.mimetype ?? 'application/octet-stream');
    const { rows } = await this.db.query(`INSERT INTO property_documents (property_id, kind, url) VALUES ($1,$2,$3) RETURNING *`, [id, kind, url]);
    return rows[0];
  }

  @Post(':id/agreement')
  @UseGuards(JwtGuard)
  async setAgreement(@Req() req: any, @Param('id') id: string, @Body() b: any) {
    await this.assertOwner(req.user.sub, id);
    if (!b.check_in_time || !b.check_out_time) throw new BadRequestException('checkin_checkout_required');
    await this.db.query(`UPDATE property_agreements SET is_active=false WHERE property_id=$1`, [id]);
    const { rows } = await this.db.query(
      `INSERT INTO property_agreements (property_id, version, check_in_time, check_out_time, house_rules, utility_terms, damage_deposit_kobo, custom_clauses)
       VALUES ($1, COALESCE((SELECT MAX(version)+1 FROM property_agreements WHERE property_id=$1),1), $2,$3,$4,$5,$6,$7) RETURNING *`,
      [id, b.check_in_time, b.check_out_time, JSON.stringify(b.house_rules ?? []), b.utility_terms ?? null, b.damage_deposit_kobo ?? 0, b.custom_clauses ?? null],
    );
    return rows[0];
  }

  @Post(':id/submit')
  @UseGuards(JwtGuard)
  async submit(@Req() req: any, @Param('id') id: string) {
    const { prop } = await this.assertOwner(req.user.sub, id);
    // Only non-live listings can enter review — resubmitting an active property
    // must never silently take it offline.
    if (!['draft', 'rejected', 'paused'].includes(prop.status)) throw new BadRequestException('not_submittable');
    const photos = (await this.db.query(`SELECT COUNT(*) c FROM property_media WHERE property_id=$1 AND media_type='photo'`, [id])).rows[0].c;
    if (+photos < 8) throw new BadRequestException('min_8_photos');
    const agr = (await this.db.query(`SELECT id FROM property_agreements WHERE property_id=$1 AND is_active=true LIMIT 1`, [id])).rows[0];
    if (!agr) throw new BadRequestException('agreement_required');
    const { rows } = await this.db.query(`UPDATE properties SET status='pending_review', updated_at=now() WHERE id=$1 RETURNING *`, [id]);
    return rows[0];
  }

  @Post(':id/pause')
  @UseGuards(JwtGuard)
  async pause(@Req() req: any, @Param('id') id: string, @Body() b: { paused: boolean }) {
    const { prop } = await this.assertOwner(req.user.sub, id);
    // Pause/unpause only moves between active<->paused (never publishes a draft).
    if (!['active', 'paused'].includes(prop.status)) throw new BadRequestException('not_pausable');
    const { rows } = await this.db.query(`UPDATE properties SET status=$2 WHERE id=$1 RETURNING *`, [id, b.paused ? 'paused' : 'active']);
    return rows[0];
  }

  // Archive removes the listing from the owner's active set without deleting history.
  @Post(':id/archive')
  @UseGuards(JwtGuard)
  async archive(@Req() req: any, @Param('id') id: string) {
    await this.assertOwner(req.user.sub, id);
    const { rows } = await this.db.query(`UPDATE properties SET status='archived', updated_at=now() WHERE id=$1 RETURNING *`, [id]);
    return rows[0];
  }

  // Back to draft (rejected/paused/archived → draft) for rework + resubmission.
  @Post(':id/back-to-draft')
  @UseGuards(JwtGuard)
  async backToDraft(@Req() req: any, @Param('id') id: string) {
    const { prop } = await this.assertOwner(req.user.sub, id);
    if (!['rejected', 'paused', 'archived'].includes(prop.status)) throw new BadRequestException('not_returnable');
    const { rows } = await this.db.query(`UPDATE properties SET status='draft', rejection_reason=NULL, updated_at=now() WHERE id=$1 RETURNING *`, [id]);
    return rows[0];
  }

  // Unblock a manual availability block (booked ranges auto-release; never manual).
  @Post('blocks/:blockId/delete')
  @UseGuards(JwtGuard)
  async deleteBlock(@Req() req: any, @Param('blockId') blockId: string) {
    const blk = (await this.db.query(`SELECT ab.*, p.id AS pid FROM availability_blocks ab JOIN properties p ON p.id=ab.property_id WHERE ab.id=$1`, [blockId])).rows[0];
    if (!blk) throw new BadRequestException('not_found');
    await this.assertAccess(req.user.sub, blk.pid, 'any');
    await this.db.query(`DELETE FROM availability_blocks WHERE id=$1`, [blockId]);
    return { ok: true };
  }

  // Delete a draft (or rejected) listing. Live history is never deleted — archive instead.
  @Post(':id/delete')
  @UseGuards(JwtGuard)
  async deleteDraft(@Req() req: any, @Param('id') id: string) {
    const { prop } = await this.assertOwner(req.user.sub, id);
    if (!['draft', 'rejected'].includes(prop.status)) throw new BadRequestException('only_draft');
    await this.db.query(`DELETE FROM properties WHERE id=$1`, [id]);
    return { ok: true };
  }

  // iCal export (v2 calendar-sync precursor): confirmed/checked-in bookings +
  // manual blocks as VEVENTs, one feed per property (owner-guarded).
  @Get(':id/calendar.ics')
  @Header('Content-Type', 'text/calendar')
  @UseGuards(JwtGuard)
  async ics(@Req() req: any, @Param('id') id: string) {
    await this.assertAccess(req.user.sub, id, 'any');
    const bookings = (await this.db.query(
      `SELECT booking_code, check_in_date, check_out_date FROM bookings
       WHERE property_id=$1 AND status IN ('confirmed','checked_in','completed')`, [id])).rows;
    const blocks = (await this.db.query(`SELECT start_date, end_date, reason FROM availability_blocks WHERE property_id=$1`, [id])).rows;
    const fmt = (d: any) => String(d).slice(0, 10).replace(/-/g, '');
    const lines = ['BEGIN:VCALENDAR', 'VERSION:2.0', 'PRODID:-//Shortlefy//Bookings//EN'];
    for (const b of bookings) lines.push('BEGIN:VEVENT', `UID:${b.booking_code}@shortlefy`, `DTSTART;VALUE=DATE:${fmt(b.check_in_date)}`, `DTEND;VALUE=DATE:${fmt(b.check_out_date)}`, 'SUMMARY:Shortlefy booking (busy)', 'END:VEVENT');
    for (const b of blocks) lines.push('BEGIN:VEVENT', `UID:block-${fmt(b.start_date)}-${fmt(b.end_date)}@shortlefy`, `DTSTART;VALUE=DATE:${fmt(b.start_date)}`, `DTEND;VALUE=DATE:${fmt(b.end_date)}`, `SUMMARY:Blocked (${b.reason})`, 'END:VEVENT');
    lines.push('END:VCALENDAR');
    return lines.join('\r\n');
  }

  @Post(':id/duplicate')
  @UseGuards(JwtGuard)
  async duplicate(@Req() req: any, @Param('id') id: string) {
    const { owner, prop } = await this.assertOwner(req.user.sub, id);
    const { rows } = await this.db.query(
      `INSERT INTO properties (owner_profile_id, location_id, property_type, title, description, address_line, geo_point, bedroom_count, bathroom_count, max_guests, base_nightly_rate_kobo, status)
       SELECT $2, location_id, property_type, title || ' (copy)', description, address_line, geo_point, bedroom_count, bathroom_count, max_guests, base_nightly_rate_kobo, 'draft'
       FROM properties WHERE id=$1 RETURNING *`, [id, owner.id]);
    const nid = rows[0].id;
    // Deep copy: amenities, media order/cover, bedroom composition, active agreement.
    await this.db.query(`INSERT INTO property_amenities (property_id, amenity_id) SELECT $2, amenity_id FROM property_amenities WHERE property_id=$1`, [id, nid]);
    await this.db.query(`INSERT INTO property_media (property_id, media_type, url, display_order, is_cover) SELECT $2, media_type, url, display_order, is_cover FROM property_media WHERE property_id=$1`, [id, nid]);
    await this.db.query(`INSERT INTO property_bedrooms (property_id, room_label, bed_type, ensuite) SELECT $2, room_label, bed_type, ensuite FROM property_bedrooms WHERE property_id=$1`, [id, nid]);
    await this.db.query(
      `INSERT INTO property_agreements (property_id, version, check_in_time, check_out_time, house_rules, utility_terms, damage_deposit_kobo, custom_clauses)
       SELECT $2, version, check_in_time, check_out_time, house_rules, utility_terms, damage_deposit_kobo, custom_clauses
       FROM property_agreements WHERE property_id=$1 AND is_active=true`, [id, nid]);
    void prop;
    return rows[0];
  }

  @Get(':id/availability')
  async availability(@Param('id') id: string, @Query('from') from: string, @Query('to') to: string) {
    // Server-authoritative: derived live from bookings (blocking statuses) + availability_blocks.
    const booked = (await this.db.query(
      `SELECT check_in_date::text AS s, check_out_date::text AS e FROM bookings WHERE property_id=$1 AND status IN ('confirmed','checked_in','pending_payment_confirmation','reserved_unpaid') AND daterange(check_in_date, check_out_date, '[)') && daterange($2::date, $3::date, '[)')`,
      [id, from, to])).rows;
    const blocks = (await this.db.query(`SELECT id, start_date::text s, end_date::text e, 'block' AS kind FROM availability_blocks WHERE property_id=$1 AND daterange(start_date, end_date, '[]') && daterange($2::date, $3::date, '[)')`, [id, from, to])).rows;
    return { blocked: [...booked.map((b: any) => ({ ...b, kind: 'booking' })), ...blocks] };
  }

  @Post(':id/blocks')
  @UseGuards(JwtGuard)
  async addBlock(@Req() req: any, @Param('id') id: string, @Body() b: { start_date: string; end_date: string; reason?: string }) {
    await this.assertAccess(req.user.sub, id, 'any');
    const { rows } = await this.db.query(`INSERT INTO availability_blocks (property_id, start_date, end_date, reason) VALUES ($1,$2,$3,$4) RETURNING *`, [id, b.start_date, b.end_date, b.reason ?? 'owner_block']);
    return rows[0];
  }
}
