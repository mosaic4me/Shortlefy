import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:shortlefy_ui/shortlefy_ui.dart';
import '../core/providers.dart';
import '../guest/property_detail_screen.dart';

// Properties (§8.3/8.4): status chips + 7-step wizard (each step PATCHes draft).
// Submission enforces >=8 photos + agreement server-side; duplicate/pause/archive live.
class PropertiesScreen extends ConsumerStatefulWidget {
  const PropertiesScreen({super.key});
  @override ConsumerState<PropertiesScreen> createState() => _PState();
}
class _PState extends ConsumerState<PropertiesScreen> {
  int step = 0;
  @override
  void initState() { super.initState(); _loadProps(); _loadTaxonomy(); }
  final titleCtl = TextEditingController();
  final propCtl = TextEditingController();
  final holdCtl = TextEditingController(text: '120');
  final fTitle = TextEditingController();
  final fDesc = TextEditingController();
  final fAddr = TextEditingController();
  final fLat = TextEditingController(text: '6.45');
  final fLng = TextEditingController(text: '3.39');
  final fGuests = TextEditingController(text: '4');
  final fRate = TextEditingController(text: '25000');
  final fBeds = TextEditingController(text: '2');
  final fBaths = TextEditingController(text: '2');
  final fWeekend = TextEditingController();
  final fCleaning = TextEditingController(text: '0');
  final fMin = TextEditingController(text: '1');
  final fMax = TextEditingController();
  final fAdvance = TextEditingController(text: '0');
  final fRules = TextEditingController();
  final fUtility = TextEditingController();
  final fDamage = TextEditingController(text: '0');
  final fClauses = TextEditingController();
  List<dynamic> myProps = [];
  List<dynamic> mediaList = [];
  final fIn = TextEditingController(text: '14:00');
  final fOut = TextEditingController(text: '12:00');
  final fDur = TextEditingController();
  final teamPhone = TextEditingController();
  String teamScope = 'calendar_only';
  List<dynamic> team = [];
  List<dynamic> taxonomy = [];
  final Set<int> pickedAmenities = {};
  String? locId;
  List<dynamic> locations = [];
  String fType = 'apartment';
  String bookingMode = 'instant';
  String paymentMode = 'full';
  String cancelPolicy = 'moderate';

  bool get _hasDraft => propCtl.text.isNotEmpty;

  void _needDraft() {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Create the draft in Step 1 first — or tap a property above to edit it.')));
  }

  // Step 2 — Structure: rooms and capacity PATCH the draft (§8.3 per-step PATCH).
  Future<void> _saveStructure() async {
    if (!_hasDraft) { _needDraft(); return; }
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    try {
      await api.patch('/properties/${propCtl.text}', {
        'max_guests': int.tryParse(fGuests.text) ?? 1,
        'bedroom_count': int.tryParse(fBeds.text) ?? 0,
        'bathroom_count': int.tryParse(fBaths.text) ?? 0,
      });
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Structure saved.')));
    } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'))); }
  }

  // Step 5 — Pricing: nightly/weekend/cleaning/min-max/advance + booking,
  // payment and cancellation modes in one save (§8.3).
  Future<void> _savePricing() async {
    if (!_hasDraft) { _needDraft(); return; }
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    try {
      await api.patch('/properties/${propCtl.text}', {
        'base_nightly_rate_kobo': ((double.tryParse(fRate.text) ?? 0) * 100).toInt(),
        if (fWeekend.text.isNotEmpty) 'weekend_nightly_rate_kobo': (double.parse(fWeekend.text) * 100).toInt(),
        'cleaning_fee_kobo': ((double.tryParse(fCleaning.text) ?? 0) * 100).toInt(),
        'min_nights': int.tryParse(fMin.text) ?? 1,
        if (fMax.text.isNotEmpty) 'max_nights': int.parse(fMax.text),
        'advance_notice_hours': int.tryParse(fAdvance.text) ?? 0,
        'booking_mode': bookingMode, 'payment_mode': paymentMode,
        'cancellation_policy': cancelPolicy, 'reservation_hold_minutes': int.tryParse(holdCtl.text) ?? 120,
      });
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Pricing saved.')));
    } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'))); }
  }
  Future<List<dynamic>> _locations() async {
    if (locations.isNotEmpty) return locations;
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    try { locations = await api.get('/properties/locations') as List? ?? []; } catch (_) {}
    return locations;
  }

  Future<void> _createFull() async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    final r = await api.post('/properties', {
      'title': fTitle.text, 'description': fDesc.text, 'address_line': fAddr.text,
      'property_type': fType, 'location_id': locId, 'geo_lat': double.parse(fLat.text), 'geo_lng': double.parse(fLng.text),
      'max_guests': int.parse(fGuests.text), 'base_nightly_rate_kobo': (double.parse(fRate.text) * 100).toInt(),
    });
    final id = r['id'];
    await api.patch('/properties/$id', {
      'bedroom_count': int.tryParse(fBeds.text) ?? 0, 'bathroom_count': int.tryParse(fBaths.text) ?? 0,
      if (fWeekend.text.isNotEmpty) 'weekend_nightly_rate_kobo': (double.parse(fWeekend.text) * 100).toInt(),
      'cleaning_fee_kobo': ((double.tryParse(fCleaning.text) ?? 0) * 100).toInt(),
      'min_nights': int.tryParse(fMin.text) ?? 1,
      if (fMax.text.isNotEmpty) 'max_nights': int.parse(fMax.text),
      'advance_notice_hours': int.tryParse(fAdvance.text) ?? 0,
    });
    setState(() => propCtl.text = id);
    _loadProps();
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Draft created — id filled below.')));
  }

  Future<void> _loadProps() async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    try { myProps = await api.post('/owners/properties', {}) as List? ?? []; } catch (_) { myProps = []; }
    setState(() {});
    _loadMedia();
  }

  Future<void> _loadMedia() async {
    if (propCtl.text.isEmpty) return;
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    try {
      final d = Map<String, dynamic>.from(await api.get('/properties/${propCtl.text}') as Map);
      mediaList = (d['media'] as List? ?? []);
    } catch (_) { mediaList = []; }
    setState(() {});
  }

  Future<void> _saveMediaOrder({String? coverId}) async {
    final order = [for (final m in mediaList) m['id'] as String];
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    await api.post('/properties/${propCtl.text}/media/reorder', {'order': order, if (coverId != null) 'cover_id': coverId});
    _loadMedia();
  }

  Future<void> _moveMedia(String id, int dir) async {
    final i = mediaList.indexWhere((m) => m['id'] == id);
    final j = i + dir;
    if (i < 0 || j < 0 || j >= mediaList.length) return;
    final tmp = mediaList[i];
    mediaList[i] = mediaList[j];
    mediaList[j] = tmp;
    setState(() {});
    await _saveMediaOrder();
  }

  Future<void> _saveAgreement() async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    await api.post('/properties/${propCtl.text}/agreement', {
      'check_in_time': fIn.text, 'check_out_time': fOut.text,
      'house_rules': [for (final r in fRules.text.split(',')) if (r.trim().isNotEmpty) {'code': r.trim().toLowerCase().replaceAll(' ', '_'), 'label': r.trim()}],
      'utility_terms': fUtility.text.isEmpty ? null : fUtility.text,
      'damage_deposit_kobo': ((double.tryParse(fDamage.text) ?? 0) * 100).toInt(),
      'custom_clauses': fClauses.text.isEmpty ? null : fClauses.text,
    });
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Agreement version saved.')));
  }

  Future<void> _submit() async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    try {
      await api.post('/properties/${propCtl.text}/submit', {});
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Submitted for verification.')));
    } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'))); }
  }

  // Ownership-proof photo → multipart POST /properties/:id/documents?kind=ownership_proof.
  // Authored-UNVERIFIED until `flutter analyze` runs; server enforces 10MB + kind.
  Future<void> _uploadProof() async {
    try {
      final picker = ImagePicker();
      final f = await picker.pickImage(source: ImageSource.gallery);
      if (f == null) return;
      final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
      final uri = Uri.parse('${api.baseUrl}/properties/${propCtl.text}/documents?kind=ownership_proof');
      final req = http.MultipartRequest('POST', uri)..headers['Authorization'] = 'Bearer ${ref.read(sessionProvider)}';
      req.files.add(await http.MultipartFile.fromPath('file', f.path));
      final res = await req.send();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(res.statusCode < 300 ? 'Proof uploaded.' : 'Upload failed ${res.statusCode}')));
    } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'))); }
  }

  Future<void> _loadTeam() async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    try { team = await api.post('/owners/team/list', {'property_id': propCtl.text}) as List? ?? []; } catch (_) { team = []; }
    setState(() {});
  }

  Future<void> _loadTaxonomy() async {
    if (taxonomy.isNotEmpty) return;
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    try { taxonomy = await api.get('/properties/amenities') as List? ?? []; } catch (_) {}
    setState(() {});
  }

  // Gallery upload → multipart POST /properties/:id/media-upload. Authored-UNVERIFIED
  // until `flutter analyze` runs (no SDK on this machine); server enforces caps.
  Future<void> _uploadMedia() async {
    try {
      final picker = ImagePicker();
      final isVideo = fDur.text.isNotEmpty;
      final XFile? f = isVideo
          ? await picker.pickVideo(source: ImageSource.gallery)
          : await picker.pickImage(source: ImageSource.gallery);
      if (f == null) return;
      final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
      final uri = Uri.parse('${api.baseUrl}/properties/${propCtl.text}/media-upload?media_type=${isVideo ? 'video' : 'photo'}${isVideo ? '&duration_seconds=${fDur.text}' : ''}');
      final req = http.MultipartRequest('POST', uri)..headers['Authorization'] = 'Bearer ${ref.read(sessionProvider)}';
      req.files.add(await http.MultipartFile.fromPath('file', f.path));
      final res = await req.send();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(res.statusCode < 300 ? 'Uploaded — compression queued.' : 'Upload failed ${res.statusCode}')));
    } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'))); }
  }
  Future<void> _createDraft() async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    await api.post('/properties', {'title': titleCtl.text.isEmpty ? 'Untitled stay' : titleCtl.text, 'location_id': '00000000-0000-0000-0000-000000000000', 'max_guests': 4, 'base_nightly_rate_kobo': 2500000, 'geo_lat': 6.45, 'geo_lng': 3.39});
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Draft created — continue the 7 steps.')));
  }

  static const _wizardLabels = ['Basics', 'Structure', 'Amenities', 'Media', 'Pricing', 'Agreement', 'Review'];

  Widget _wizardCard(Widget child) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
    child: child,
  );

  Widget _wizardStep() {
    switch (step) {
      case 0:
        return _wizardCard(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Type, title, description, address + map pin, neighborhood.', style: TextStyle(fontSize: 13, color: Colors.grey)),
          const SizedBox(height: 8),
          FutureBuilder(future: _locations(), builder: (ctx, snap) => DropdownButton<String>(value: locId, hint: const Text('Neighborhood'),
            items: [for (final l in locations) DropdownMenuItem(value: l['id'] as String, child: Text('${l['neighborhood']}, ${l['city']}'))],
            onChanged: (v) => setState(() => locId = v))),
          DropdownButton<String>(value: fType, hint: const Text('Property type'),
            items: const [DropdownMenuItem(value: 'apartment', child: Text('Apartment')), DropdownMenuItem(value: 'house', child: Text('House')), DropdownMenuItem(value: 'studio', child: Text('Studio')), DropdownMenuItem(value: 'duplex', child: Text('Duplex')), DropdownMenuItem(value: 'penthouse', child: Text('Penthouse')), DropdownMenuItem(value: 'villa', child: Text('Villa')), DropdownMenuItem(value: 'hotel_room', child: Text('Hotel room')), DropdownMenuItem(value: 'guest_house', child: Text('Guest house'))],
            onChanged: (v) => setState(() => fType = v ?? 'apartment')),
          TextField(controller: fTitle, decoration: const InputDecoration(labelText: 'Title')),
          TextField(controller: fDesc, decoration: const InputDecoration(labelText: 'Description')),
          TextField(controller: fAddr, decoration: const InputDecoration(labelText: 'Full address (hidden pre-booking)')),
          Row(children: [Expanded(child: TextField(controller: fLat, decoration: const InputDecoration(labelText: 'Lat'))), Expanded(child: TextField(controller: fLng, decoration: const InputDecoration(labelText: 'Lng')))]),
          const SizedBox(height: 8),
          ShortlefyButton(label: 'Create draft', onPressed: _createFull),
        ]));
      case 1:
        return _wizardCard(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Bedrooms, bathrooms, beds per room, max guests.', style: TextStyle(fontSize: 13, color: Colors.grey)),
          const SizedBox(height: 8),
          if (!_hasDraft) const Text('Create the draft in Step 1 first — or tap a property above.', style: TextStyle(color: ShortlefyColors.maroon)),
          Row(children: [Expanded(child: TextField(controller: fGuests, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Max guests'))), Expanded(child: TextField(controller: fBeds, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Bedrooms'))), Expanded(child: TextField(controller: fBaths, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Bathrooms')))]),
          const SizedBox(height: 8),
          ShortlefyButton(label: 'Save structure', onPressed: _saveStructure, primary: false),
        ]));
      case 2:
        return _wizardCard(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Full taxonomy multi-select.', style: TextStyle(fontSize: 13, color: Colors.grey)),
          if (!_hasDraft) const Text('Create the draft in Step 1 first — or tap a property above.', style: TextStyle(color: ShortlefyColors.maroon)),
          FutureBuilder(future: _loadTaxonomy(), builder: (ctx, snap) => Column(children: [
            for (final a in taxonomy)
              CheckboxListTile(value: pickedAmenities.contains(a['id']),
                onChanged: (v) => setState(() { if (v == true) { pickedAmenities.add(a['id']); } else { pickedAmenities.remove(a['id']); } }),
                title: Text('${a['label']} (${a['category']})')),
            ShortlefyButton(label: 'Save amenities', onPressed: () async {
              if (!_hasDraft) { _needDraft(); return; }
              final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
              await api.post('/properties/${propCtl.text}/amenities', {'amenity_ids': pickedAmenities.toList()});
              if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Amenities saved.')));
            }, primary: false),
          ])),
        ]));
      case 3:
        return _wizardCard(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Min 8 photos, reorder, cover, optional ≤60s reel (server-compressed). Currently ${mediaList.length} uploaded.', style: const TextStyle(fontSize: 13, color: Colors.grey)),
          if (!_hasDraft) const Text('Create the draft in Step 1 first — or tap a property above.', style: TextStyle(color: ShortlefyColors.maroon)),
          Row(children: [Expanded(child: TextField(controller: fDur, keyboardType: TextInputType.number, decoration: const InputDecoration(hintText: 'Video seconds (blank for photo)'))),
            IconButton(icon: const Icon(Icons.upload), onPressed: _uploadMedia),
            IconButton(icon: const Icon(Icons.refresh), onPressed: _loadMedia)]),
          for (final m in mediaList) ListTile(
            leading: (m['media_type'] == 'photo' && (m['url'] ?? '').toString().isNotEmpty)
                ? ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.network(m['url'], width: 48, height: 48, fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(width: 48, height: 48, color: ShortlefyColors.bone)))
                : const Icon(Icons.movie),
            title: Text('${m['media_type']} #${m['display_order']}${m['is_cover'] == true ? ' · COVER' : ''}'),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(icon: const Icon(Icons.arrow_upward), onPressed: () => _moveMedia(m['id'], -1)),
              IconButton(icon: const Icon(Icons.arrow_downward), onPressed: () => _moveMedia(m['id'], 1)),
              IconButton(icon: const Icon(Icons.star, color: ShortlefyColors.maroon), onPressed: () => _saveMediaOrder(coverId: m['id'])),
            ]),
          ),
        ]));
      case 4:
        return _wizardCard(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Nightly, weekend override, cleaning fee, min/max nights, full vs deposit, instant vs request.', style: TextStyle(fontSize: 13, color: Colors.grey)),
          const SizedBox(height: 8),
          if (!_hasDraft) const Text('Create the draft in Step 1 first — or tap a property above.', style: TextStyle(color: ShortlefyColors.maroon)),
          Row(children: [Expanded(child: TextField(controller: fRate, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: '₦/night'))), Expanded(child: TextField(controller: fWeekend, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Weekend ₦/night (opt)'))), Expanded(child: TextField(controller: fCleaning, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Cleaning ₦')))]),
          Row(children: [Expanded(child: TextField(controller: fMin, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Min nights'))), Expanded(child: TextField(controller: fMax, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Max nights (opt)'))), Expanded(child: TextField(controller: fAdvance, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Advance hrs')))]),
          Wrap(spacing: 8, children: [
            DropdownButton<String>(value: bookingMode, items: const [DropdownMenuItem(value: 'instant', child: Text('Instant')), DropdownMenuItem(value: 'request', child: Text('Request'))], onChanged: (v) => setState(() => bookingMode = v!)),
            DropdownButton<String>(value: paymentMode, items: const [DropdownMenuItem(value: 'full', child: Text('Full')), DropdownMenuItem(value: 'deposit', child: Text('Deposit'))], onChanged: (v) => setState(() => paymentMode = v!)),
            DropdownButton<String>(value: cancelPolicy, items: const [DropdownMenuItem(value: 'flexible', child: Text('Flexible')), DropdownMenuItem(value: 'moderate', child: Text('Moderate')), DropdownMenuItem(value: 'firm', child: Text('Firm'))], onChanged: (v) => setState(() => cancelPolicy = v!)),
          ]),
          TextField(controller: holdCtl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Hold window minutes (30–1440)')),
          const SizedBox(height: 8),
          ShortlefyButton(label: 'Save pricing', onPressed: _savePricing, primary: false),
        ]));
      case 5:
        return _wizardCard(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Check-in/out, house rules, utilities, damage deposit, custom clauses.', style: TextStyle(fontSize: 13, color: Colors.grey)),
          const SizedBox(height: 8),
          if (!_hasDraft) const Text('Create the draft in Step 1 first — or tap a property above.', style: TextStyle(color: ShortlefyColors.maroon)),
          Row(children: [Expanded(child: TextField(controller: fIn, decoration: const InputDecoration(labelText: 'Check-in HH:MM'))), Expanded(child: TextField(controller: fOut, decoration: const InputDecoration(labelText: 'Check-out HH:MM')))]),
          TextField(controller: fRules, decoration: const InputDecoration(labelText: 'House rules (comma-separated)')),
          TextField(controller: fUtility, decoration: const InputDecoration(labelText: 'Utility terms')),
          TextField(controller: fDamage, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Damage deposit ₦')),
          TextField(controller: fClauses, decoration: const InputDecoration(labelText: 'Custom clauses')),
          const SizedBox(height: 8),
          ShortlefyButton(label: 'Save agreement', onPressed: () { if (!_hasDraft) { _needDraft(); return; } _saveAgreement(); }, primary: false),
        ]));
      default:
        return _wizardCard(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Guest-exact preview, then submit for verification (server enforces ≥8 photos + agreement).', style: TextStyle(fontSize: 13, color: Colors.grey)),
          const SizedBox(height: 8),
          ShortlefyButton(label: 'Upload ownership proof', onPressed: () { if (!_hasDraft) { _needDraft(); return; } _uploadProof(); }, primary: false),
          ShortlefyButton(label: 'Preview as guest', onPressed: () {
            if (!_hasDraft) { _needDraft(); return; }
            Navigator.push(context, MaterialPageRoute(builder: (_) => PropertyDetailScreen(id: propCtl.text)));
          }, primary: false),
          ShortlefyButton(label: 'Submit for verification', onPressed: () { if (!_hasDraft) { _needDraft(); return; } _submit(); }),
          const SizedBox(height: 8),
          ShortlefyButton(label: 'Archive listing', onPressed: () async {
            if (!_hasDraft) { _needDraft(); return; }
            final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
            await api.post('/properties/${propCtl.text}/archive', {});
            if (!mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Archived (history kept).')));
          }, primary: false, destructive: true),
        ]));
    }
  }
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ShortlefyColors.canvas,
      appBar: AppBar(title: Text('Properties', style: ShortlefyType.headline(context, size: 20))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 110), children: [
        const SectionHeader(title: 'My properties'),
        const SizedBox(height: 8),
        for (final mp in myProps)
          ListTile(title: Text(mp['title'] ?? ''),
            subtitle: Text('${mp['status']} · ${mp['bookings_30d']} bookings/30d${mp['status'] == 'rejected' && (mp['rejection_reason'] ?? '') != '' ? '\nWhy: ${mp['rejection_reason']}' : ''}'),
            onTap: () { setState(() => propCtl.text = mp['id']); _loadMedia(); _loadTeam(); },
            trailing: PopupMenuButton<String>(onSelected: (v) async {
              final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
              if (v == 'pause') await api.post("/properties/${mp['id']}/pause", {'paused': true});
              if (v == 'unpause') await api.post("/properties/${mp['id']}/pause", {'paused': false});
              if (v == 'duplicate') await api.post("/properties/${mp['id']}/duplicate", {});
              if (v == 'archive') await api.post("/properties/${mp['id']}/archive", {});
              if (v == 'draft') await api.post("/properties/${mp['id']}/back-to-draft", {});
              if (v == 'delete') await api.post("/properties/${mp['id']}/delete", {});
              _loadProps();
            }, itemBuilder: (_) => const [
              PopupMenuItem(value: 'pause', child: Text('Pause')),
              PopupMenuItem(value: 'unpause', child: Text('Unpause')),
              PopupMenuItem(value: 'duplicate', child: Text('Duplicate')),
              PopupMenuItem(value: 'archive', child: Text('Archive')),
              PopupMenuItem(value: 'draft', child: Text('Back to draft')),
              PopupMenuItem(value: 'delete', child: Text('Delete draft')),
            ])),
        const Divider(),
        // Real 7-step wizard (§8.3): one card per step, Back/Continue paging,
        // each step PATCHes the draft — no more flat mixed form.
        SectionHeader(title: 'Listing wizard — Step ${step + 1} of 7'),
        const SizedBox(height: 8),
        Row(children: [
          for (var k = 0; k < 7; k++) ...[
            Expanded(child: Column(children: [
              Container(height: 6,
                decoration: BoxDecoration(color: k <= step ? ShortlefyColors.maroon : ShortlefyColors.line, borderRadius: BorderRadius.circular(3))),
              const SizedBox(height: 3),
              Text(_wizardLabels[k], maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 9, fontWeight: FontWeight.w600, color: k <= step ? ShortlefyColors.maroon : Colors.grey)),
            ])),
            if (k < 6) const SizedBox(width: 4),
          ],
        ]),
        const SizedBox(height: 10),
        _wizardStep(),
        const SizedBox(height: 8),
        Row(children: [
          if (step > 0) Expanded(child: ShortlefyButton(label: 'Back', primary: false, onPressed: () => setState(() => step--))),
          if (step > 0) const SizedBox(width: 8),
          if (step < 6) Expanded(child: ShortlefyButton(label: 'Continue', onPressed: () => setState(() => step++))),
        ]),
        const Divider(),
        const SectionHeader(title: 'Selected property'),
        TextField(controller: propCtl, decoration: const InputDecoration(labelText: 'Property ID (tap a property above to fill)')),
        const Divider(),
        const SectionHeader(title: 'Team access'),
        Row(children: [Expanded(child: TextField(controller: teamPhone, keyboardType: TextInputType.phone, decoration: const InputDecoration(hintText: 'Co-manager phone'))),
          DropdownButton<String>(value: teamScope, items: const [DropdownMenuItem(value: 'calendar_only', child: Text('Calendar')), DropdownMenuItem(value: 'full', child: Text('Full'))], onChanged: (v) => setState(() => teamScope = v!)),
          IconButton(icon: const Icon(Icons.person_add), onPressed: () async {
            final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
            await api.post('/owners/team/invite', {'property_id': propCtl.text, 'phone_number': teamPhone.text, 'permission_scope': teamScope});
            _loadTeam();
          }),
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadTeam)]),
        for (final m in team) ListTile(title: Text(m['full_name'] ?? m['phone_number'] ?? ''), subtitle: Text(m['permission_scope'] ?? ''),
          trailing: IconButton(icon: const Icon(Icons.remove), onPressed: () async {
            final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
            await api.post('/owners/team/remove', {'property_id': propCtl.text, 'user_id': m['user_id']});
            _loadTeam();
          })),
      ]),
      floatingActionButton: FloatingActionButton(onPressed: _createDraft, child: const Icon(Icons.add)),
    );
  }
}
