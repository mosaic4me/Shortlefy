import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:shortlefy_ui/shortlefy_ui.dart';
import '../core/providers.dart';
import 'property_detail_screen.dart';

// Discover (§7.2): admin-curated collections carousel (covers, never algorithmic)
// + destination autocomplete + dates/guests + glass filter sheet (price, type,
// bedrooms, bathrooms, full amenity taxonomy, instant-only, rating) + list/map.
// Only active/verified inventory (server-enforced).
class DiscoverScreen extends ConsumerStatefulWidget {
  const DiscoverScreen({super.key});
  @override ConsumerState<DiscoverScreen> createState() => _DiscoverState();
}

class _DiscoverState extends ConsumerState<DiscoverScreen> {
  List<dynamic> results = [];
  List<dynamic> collections = [];
  List<dynamic> suggestions = [];
  bool loading = true;
  final searchCtl = TextEditingController();
  final inCtl = TextEditingController(text: '2026-11-01');
  final outCtl = TextEditingController(text: '2026-11-03');
  final guestsCtl = TextEditingController(text: '2');
  final maxPriceCtl = TextEditingController();
  final bedsCtl = TextEditingController();
  final bathsCtl = TextEditingController();
  String? propType;
  String? minRating;
  bool instantOnly = false;
  bool mapView = false;
  List<dynamic> taxonomy = [];
  final Set<String> pickedAmen = {};

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() => loading = true);
    try {
      final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
      collections = await api.get('/collections') as List? ?? [];
      final q = <String, String>{};
      if (searchCtl.text.isNotEmpty) q['city'] = searchCtl.text;
      if (guestsCtl.text.isNotEmpty) q['guests'] = guestsCtl.text;
      if (maxPriceCtl.text.isNotEmpty) q['max_price_kobo'] = (double.parse(maxPriceCtl.text) * 100).toInt().toString();
      if (propType != null) q['property_type'] = propType!;
      if (bedsCtl.text.isNotEmpty) q['min_bedrooms'] = bedsCtl.text;
      if (bathsCtl.text.isNotEmpty) q['min_bathrooms'] = bathsCtl.text;
      if (inCtl.text.isNotEmpty && outCtl.text.isNotEmpty) { q['check_in'] = inCtl.text; q['check_out'] = outCtl.text; }
      if (instantOnly) q['instant_only'] = 'true';
      if (minRating != null) q['min_rating'] = minRating!;
      if (pickedAmen.isNotEmpty) {
        // amenity codes → ids resolved from the taxonomy cache
        final ids = [for (final a in taxonomy) if (pickedAmen.contains(a['code'])) '${a['id']}'];
        if (ids.isNotEmpty) q['amenities'] = ids.join(',');
      }
      final qs = q.entries.map((e) => '${e.key}=${Uri.encodeComponent(e.value)}').join('&');
      results = await api.get('/properties/search${qs.isEmpty ? '' : '?$qs'}') as List? ?? [];
    } catch (_) { results = []; } finally { if (mounted) setState(() => loading = false); }
  }

  Future<void> _suggest(String text) async {
    if (text.isEmpty) { setState(() => suggestions = []); return; }
    try {
      suggestions = await (ref.read(apiProvider)..token = ref.read(sessionProvider)).get('/properties/locations?q=${Uri.encodeComponent(text)}') as List? ?? [];
    } catch (_) { suggestions = []; }
    setState(() {});
  }

  Future<void> _taxonomy() async {
    if (taxonomy.isNotEmpty) return;
    try { taxonomy = await (ref.read(apiProvider)..token = ref.read(sessionProvider)).get('/properties/amenities') as List? ?? []; } catch (_) {}
  }

  void _openFilters() {
    showModalBottomSheet(context: context, backgroundColor: Colors.transparent, isScrollControlled: true, builder: (ctx) => GlassPanel(child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
      TextField(controller: maxPriceCtl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Max price ₦/night')),
      Row(children: [
        Expanded(child: TextField(controller: bedsCtl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Min bedrooms'))),
        Expanded(child: TextField(controller: bathsCtl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Min bathrooms'))),
      ]),
      DropdownButton<String>(value: propType, hint: const Text('Property type'), items: const [DropdownMenuItem(value: 'apartment', child: Text('Apartment')), DropdownMenuItem(value: 'studio', child: Text('Studio')), DropdownMenuItem(value: 'duplex', child: Text('Duplex')), DropdownMenuItem(value: 'hotel_room', child: Text('Hotel room')), DropdownMenuItem(value: 'penthouse', child: Text('Penthouse')), DropdownMenuItem(value: 'villa', child: Text('Villa'))], onChanged: (v) => setState(() => propType = v)),
      DropdownButton<String>(value: minRating, hint: const Text('Min rating'), items: const [DropdownMenuItem(value: '4.5', child: Text('4.5+')), DropdownMenuItem(value: '4.0', child: Text('4.0+')), DropdownMenuItem(value: '3.0', child: Text('3.0+'))], onChanged: (v) => setState(() => minRating = v)),
      CheckboxListTile(value: instantOnly, onChanged: (v) => setState(() => instantOnly = v ?? false), title: const Text('Instant book only')),
      const Chip(label: Text('Verified only — always on'), avatar: Icon(Icons.verified, size: 16)),
      FutureBuilder(future: _taxonomy(), builder: (_, __) => Wrap(spacing: 6, children: [
        for (final a in taxonomy)
          FilterChip(label: Text(a['label'] ?? ''), selected: pickedAmen.contains(a['code']), onSelected: (v) => setState(() { if (v) { pickedAmen.add(a['code']); } else { pickedAmen.remove(a['code']); } })),
      ])),
      ShortlefyButton(label: 'Apply', onPressed: () { Navigator.pop(ctx); _load(); }),
    ]))));
  }

  void _openDetail(Map<String, dynamic> p) => Navigator.push(context, MaterialPageRoute(
      builder: (_) => PropertyDetailScreen(id: p['id'], checkIn: inCtl.text, checkOut: outCtl.text, guests: int.tryParse(guestsCtl.text) ?? 2)));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Discover', style: ShortlefyType.titleSerif(context, size: 24))),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(16), children: [
              SizedBox(height: 150, child: ListView(scrollDirection: Axis.horizontal, children: [
                for (final c in collections)
                  Container(width: 250, margin: const EdgeInsets.only(right: 12),
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), color: ShortlefyColors.obsidian,
                      image: c['cover_image_url'] != null ? DecorationImage(image: NetworkImage(c['cover_image_url']), fit: BoxFit.cover, colorFilter: ColorFilter.mode(Colors.black.withValues(alpha: 0.45), BlendMode.darken)) : null),
                    padding: const EdgeInsets.all(14),
                    child: Column(mainAxisAlignment: MainAxisAlignment.end, crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(c['title'] ?? '', style: const TextStyle(color: ShortlefyColors.champagneGold, fontFamily: 'Fraunces', fontSize: 17)),
                      if (c['subtitle'] != null) Text('${c['subtitle']}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                      Text('${(c['properties'] as List? ?? []).length} stays', style: const TextStyle(color: Colors.white70, fontSize: 11)),
                    ])),
              ])),
              const SizedBox(height: 8),
              TextField(controller: searchCtl, decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'City or neighborhood'),
                onChanged: _suggest, onSubmitted: (_) => setState(() => suggestions = [])),
              if (suggestions.isNotEmpty)
                ...[for (final s in suggestions.take(5)) ListTile(
                  dense: true, leading: const Icon(Icons.place),
                  title: Text('${s['neighborhood'] ?? ''}, ${s['city'] ?? ''}'),
                  onTap: () { searchCtl.text = '${s['city']}'; setState(() => suggestions = []); _load(); },
                )],
              Row(children: [
                Expanded(child: TextField(controller: inCtl, decoration: const InputDecoration(labelText: 'Check-in'))),
                Expanded(child: TextField(controller: outCtl, decoration: const InputDecoration(labelText: 'Check-out'))),
                Expanded(child: TextField(controller: guestsCtl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Guests'))),
              ]),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: ShortlefyButton(label: 'Search + Filters', onPressed: _openFilters)),
                const SizedBox(width: 8),
                IconButton(icon: Icon(mapView ? Icons.list : Icons.map), onPressed: () => setState(() => mapView = !mapView)),
              ]),
              const SizedBox(height: 12),
              // Map pins use APPROXIMATE positions (~1km grid, §7.3) — exact address never leaves the server pre-booking.
              if (mapView)
                SizedBox(height: 420, child: GoogleMap(
                  initialCameraPosition: const CameraPosition(target: LatLng(6.45, 3.39), zoom: 11),
                  markers: {
                    for (final p in results)
                      if (p['approx_lat'] != null && p['approx_lng'] != null)
                        Marker(markerId: MarkerId('${p['id']}'), position: LatLng((p['approx_lat'] as num).toDouble(), (p['approx_lng'] as num).toDouble()),
                          infoWindow: InfoWindow(title: p['title'] ?? '', snippet: p['neighborhood'] ?? ''),
                          onTap: () => _openDetail(Map<String, dynamic>.from(p))),
                  },
                )),
              if (!mapView)
                for (final p in results)
                PropertyCard(
                  title: p['title'] ?? '', neighborhood: p['neighborhood'] ?? '',
                  priceLabel: '₦${((p['base_nightly_rate_kobo'] ?? 0) / 100).toStringAsFixed(0)}/night',
                  imageUrl: p['cover_url'] ?? p['first_photo'],
                  isVideo: p['first_media_type'] == 'video',
                  amenityCodes: (p['amenity_codes'] as List?)?.map((e) => '$e').toList() ?? const [],
                  rating: (p['average_rating'] as num?)?.toDouble(), reviewCount: p['review_count'] as int?,
                  bookingModeLabel: (p['booking_mode'] == 'instant') ? 'Instant Book' : 'Request to Book',
                  onTap: () => _openDetail(Map<String, dynamic>.from(p)),
                ),
            ]),
    );
  }
}
