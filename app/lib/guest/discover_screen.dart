import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:shortlefy_ui/shortlefy_ui.dart';
import '../core/providers.dart';
import 'profile_screen.dart';
import 'property_detail_screen.dart';

// Discover (§7.2) on the reference standard: location header, serif hero
// headline, smart search pill, featured photo card with glass stat bar,
// recommendation rail, then the full result list + map toggle. All data is
// live (collections, search, taxonomy); only verified inventory ever appears.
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
  String? sort;
  bool instantOnly = false;
  bool mapView = false;
  List<dynamic> taxonomy = [];
  final Set<String> pickedAmen = {};
  final askCtl = TextEditingController();
  Timer? _debounce;

  @override
  void initState() { super.initState(); _load(); }

  @override
  void dispose() {
    _debounce?.cancel();
    searchCtl.dispose(); inCtl.dispose(); outCtl.dispose(); guestsCtl.dispose();
    maxPriceCtl.dispose(); bedsCtl.dispose(); bathsCtl.dispose(); askCtl.dispose();
    super.dispose();
  }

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
      if (sort != null) q['sort'] = sort!;
      if (pickedAmen.isNotEmpty) {
        final ids = [for (final a in taxonomy) if (pickedAmen.contains(a['code'])) '${a['id']}'];
        if (ids.isNotEmpty) q['amenities'] = ids.join(',');
      }
      final qs = q.entries.map((e) => '${e.key}=${Uri.encodeComponent(e.value)}').join('&');
      results = await api.get('/properties/search${qs.isEmpty ? '' : '?$qs'}') as List? ?? [];
    } catch (_) { results = []; } finally { if (mounted) setState(() => loading = false); }
  }

  Future<void> _suggest(String text) async {
    _debounce?.cancel();
    if (text.isEmpty) { setState(() => suggestions = []); return; }
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      try {
        final found = await (ref.read(apiProvider)..token = ref.read(sessionProvider)).get('/properties/locations?q=${Uri.encodeComponent(text)}') as List? ?? [];
        if (!mounted) return;
        setState(() => suggestions = found);
      } catch (_) { if (mounted) setState(() => suggestions = []); }
    });
  }

  Future<void> _taxonomy() async {
    if (taxonomy.isNotEmpty) return;
    try { taxonomy = await (ref.read(apiProvider)..token = ref.read(sessionProvider)).get('/properties/amenities') as List? ?? []; } catch (_) {}
    if (!mounted) return;
    setState(() {});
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
      DropdownButton<String>(value: sort, hint: const Text('Sort: recommended'), items: const [DropdownMenuItem(value: 'price_asc', child: Text('Price: low to high')), DropdownMenuItem(value: 'price_desc', child: Text('Price: high to low'))], onChanged: (v) => setState(() => sort = v)),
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

  // See All: every live result as compact rows in a sheet (never a dead tap).
  void _seeAll() {
    showModalBottomSheet(context: context, backgroundColor: Colors.transparent, isScrollControlled: true,
      builder: (ctx) => GlassPanel(child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('${results.length} stays', style: ShortlefyType.headline(context, size: 18)),
        const SizedBox(height: 8),
        SizedBox(height: 380, child: ListView(children: [
          for (final p in results)
            ListTile(
              leading: ((p['cover_url'] ?? p['first_photo']) != null)
                  ? ClipRRect(borderRadius: BorderRadius.circular(10),
                      child: Image.network(p['cover_url'] ?? p['first_photo'], width: 56, height: 56, fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(width: 56, height: 56, color: ShortlefyColors.mist)))
                  : Container(width: 56, height: 56, decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), color: ShortlefyColors.mist)),
              title: Text('${p['title'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text('${p['neighborhood'] ?? ''} · ₦${(((p['base_nightly_rate_kobo'] ?? 0) as num) / 100).toStringAsFixed(0)}/night'),
              trailing: (p['average_rating'] != null)
                  ? Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.star, size: 14, color: ShortlefyColors.maroon),
                      Text(' ${(p['average_rating'] as num).toStringAsFixed(1)}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                    ])
                  : null,
              onTap: () { Navigator.pop(ctx); _openDetail(Map<String, dynamic>.from(p)); },
            ),
        ])),
      ])));
  }

  // Curated collection sheet: the admin-picked set with tap-through to detail.
  void _openCollection(Map<String, dynamic> c) {
    final props = (c['properties'] as List? ?? []);
    showModalBottomSheet(context: context, backgroundColor: Colors.transparent, isScrollControlled: true,
      builder: (ctx) => GlassPanel(child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(c['title'] ?? '', style: ShortlefyType.headline(context, size: 20)),
        if (c['subtitle'] != null) Text('${c['subtitle']}', style: const TextStyle(color: Colors.grey)),
        const SizedBox(height: 8),
        if ((c['properties'] as List? ?? []).isEmpty)
          const Padding(padding: EdgeInsets.symmetric(vertical: 16), child: Text('No stays in this collection yet.', style: TextStyle(color: Colors.grey))),
        SizedBox(height: 320, child: ListView(children: [
          for (final p in props)
            ListTile(
              leading: ((p['photo'] ?? '') as String).isNotEmpty
                  ? ClipRRect(borderRadius: BorderRadius.circular(10),
                      child: Image.network(p['photo'], width: 56, height: 56, fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(width: 56, height: 56, color: ShortlefyColors.mist)))
                  : Container(width: 56, height: 56,
                      decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), color: ShortlefyColors.mist),
                      child: const Icon(Icons.photo, color: Colors.grey)),
              title: Text(p['title'] ?? '', maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text('${p['neighborhood'] ?? ''} · ₦${(((p['base_nightly_rate_kobo'] ?? 0) as num) / 100).toStringAsFixed(0)}/night'),
              trailing: (p['average_rating'] != null)
                  ? Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.star, size: 14, color: ShortlefyColors.maroon),
                      Text(' ${(p['average_rating'] as num).toStringAsFixed(1)}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                    ])
                  : null,
              onTap: () { Navigator.pop(ctx); _openDetail(Map<String, dynamic>.from(p)); },
            ),
        ])),
      ])));
  }

  // Concierge (reference screen 3): every tile wired to a real destination.
  // Nearby = instant-book search · Smart = full filters · Price = value sort.
  // Ask bar files a real support thread.
  void _openConcierge() {
    showModalBottomSheet(context: context, backgroundColor: Colors.transparent, isScrollControlled: true,
      builder: (ctx) => ConciergeSheet(
        onClose: () => Navigator.pop(ctx),
        onNearby: () { Navigator.pop(ctx); setState(() => instantOnly = true); _load(); },
        onSmartSearch: () { Navigator.pop(ctx); _openFilters(); },
        onPriceInsights: () { Navigator.pop(ctx); _sortByPrice(); },
        askCtl: askCtl,
        onAsk: () async {
          final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
          try {
            await api.post('/conversations/support', {'body': askCtl.text});
            askCtl.clear();
            if (!mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Sent to support — see Inbox.')));
          } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'))); }
        },
      ));
  }

  Future<void> _sortByPrice() async {
    // Value view: server-sorted cheapest-first (§2.3 — never sort a page client-side).
    setState(() => sort = 'price_asc');
    await _load();
  }

  String get _cityLabel {
    if (searchCtl.text.isNotEmpty) return searchCtl.text;
    if (results.isNotEmpty) return '${results.first['city'] ?? 'Lagos'}';
    return 'Lagos, NG';
  }

  // Live stat trio (reference rhythm): counts derived from the live result
  // set — never mocked, honest when empty.
  Widget _statTrio() {
    final cities = {for (final p in results) '${p['city'] ?? ''}'}.where((c) => c.isNotEmpty).length;
    final instant = results.where((p) => p['booking_mode'] == 'instant').length;
    return StatTrio(tiles: [
      StatTile(icon: Icons.apartment_outlined, caption: 'Verified stays', value: '${results.length}'),
      StatTile(icon: Icons.place_outlined, caption: 'Cities', value: '$cities'),
      StatTile(icon: Icons.bolt_outlined, caption: 'Instant book', value: '$instant'),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final hero = results.isNotEmpty ? Map<String, dynamic>.from(results.first) : null;
    final rail = results.length > 1 ? results.sublist(1, results.length > 5 ? 5 : results.length) : <dynamic>[];
    final rest = results.length > 5 ? results.sublist(5) : <dynamic>[];
    // Progressive first paint: chrome (header, hero type, search, filters) renders
    // instantly; only the results region waits on the network. Empty states are
    // honest — never mocked listings.
    final loadingResults = loading && results.isEmpty && collections.isEmpty;
    return Scaffold(
      backgroundColor: ShortlefyColors.canvas,
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 78),
        child: GestureDetector(
          onTap: _openConcierge,
          child: Container(width: 56, height: 56,
            decoration: BoxDecoration(shape: BoxShape.circle, color: ShortlefyColors.navy,
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.25), blurRadius: 14)]),
            child: const Icon(Icons.auto_awesome, color: Colors.white, size: 26)),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        color: ShortlefyColors.maroon,
        backgroundColor: Colors.white,
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 56, 20, 110), children: [
              // Header: location pin + label · bell + identity.
              Row(children: [
                Container(width: 48, height: 48,
                  decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
                  child: const Icon(Icons.location_on_outlined, color: ShortlefyColors.ink)),
                const SizedBox(width: 10),
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Location', style: TextStyle(fontSize: 12, color: Colors.grey)),
                  Text(_cityLabel, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: ShortlefyColors.ink)),
                ]),
                const Spacer(),
                GestureDetector(
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfileScreen())),
                  child: Container(width: 48, height: 48,
                    decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
                    child: const Icon(Icons.notifications_outlined, color: ShortlefyColors.ink)),
                ),
                const SizedBox(width: 8),
                Container(width: 48, height: 48,
                  decoration: const BoxDecoration(shape: BoxShape.circle, color: ShortlefyColors.maroon),
                  child: const Icon(Icons.person, color: Colors.white)),
              ]),
              const SizedBox(height: 18),
              Text('Shortlefy Knows\nYour Next Stay',
                  style: ShortlefyType.hero(context)),
              const SizedBox(height: 16),
              SearchPill(controller: searchCtl, onTune: _openFilters, onChanged: _suggest, onSubmit: () => setState(() => suggestions = [])),
              if (suggestions.isNotEmpty)
                ...[for (final s in suggestions.take(4)) ListTile(
                  dense: true, leading: const Icon(Icons.place),
                  title: Text('${s['neighborhood'] ?? ''}, ${s['city'] ?? ''}'),
                  onTap: () { searchCtl.text = '${s['city']}'; setState(() => suggestions = []); _load(); },
                )],
              const SizedBox(height: 14),
              _statTrio(),
              const SizedBox(height: 18),
              // Admin-curated collections (never algorithmic in v1).
              if (collections.isNotEmpty)
                SizedBox(height: 148, child: ListView(scrollDirection: Axis.horizontal, children: [
                  for (final c in collections)
                    GestureDetector(
                      onTap: () => _openCollection(Map<String, dynamic>.from(c)),
                      child: Container(width: 240, margin: const EdgeInsets.only(right: 12),
                      decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), color: ShortlefyColors.navy,
                        image: c['cover_image_url'] != null
                            ? DecorationImage(image: NetworkImage(c['cover_image_url']), fit: BoxFit.cover,
                                colorFilter: ColorFilter.mode(Colors.black.withValues(alpha: 0.45), BlendMode.darken))
                            : null),
                      padding: const EdgeInsets.all(14),
                      child: Column(mainAxisAlignment: MainAxisAlignment.end, crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(c['title'] ?? '', style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
                        if (c['subtitle'] != null) Text('${c['subtitle']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 12)),
                        Text('${(c['properties'] as List? ?? []).length} stays', style: const TextStyle(color: Colors.white70, fontSize: 11)),
                      ]))),
                ])),
              const SizedBox(height: 18),
              // Featured photo card.
              if (hero != null) _FeaturedCard(hero: hero, onOpen: () => _openDetail(hero)),
              const SizedBox(height: 18),
              SectionHeader(title: 'Recommendation', actionLabel: 'See All', onAction: _seeAll),
              const SizedBox(height: 10),
              SizedBox(height: 150, child: ListView(scrollDirection: Axis.horizontal, children: [
                for (final p in rail) _RailCard(p: Map<String, dynamic>.from(p), onOpen: () => _openDetail(Map<String, dynamic>.from(p))),
              ])),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: ShortlefyButton(label: 'Dates · Guests', onPressed: _openFilters, primary: false)),
                const SizedBox(width: 8),
                IconButton(icon: Icon(mapView ? Icons.list : Icons.map), onPressed: () => setState(() => mapView = !mapView)),
              ]),
              const SizedBox(height: 12),
              // Results region: spinner while loading, honest empty state when
              // done with nothing (backend unreachable or no matches) — never
              // mocked listings. Map pins use APPROXIMATE positions (~1km grid,
              // §7.3) — exact address never leaves the server pre-booking.
              if (loadingResults) const DiscoverSkeleton(),
              if (!loadingResults && results.isEmpty)
                Container(padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                  child: const Column(children: [
                    Icon(Icons.search_off, size: 36, color: ShortlefyColors.maroon),
                    SizedBox(height: 8),
                    Text('No stays found', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                    Text('Check your connection or try different dates and filters.', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey)),
                  ])),
              if (results.isNotEmpty && mapView)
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
              if (results.isNotEmpty && !mapView)
                for (final p in rest)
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
      ),
    );
  }
}

/// Featured photo card (reference): full-bleed photo, glass chip + arrow
/// overlays, bottom glass stat bar (beds / baths / sleeps — shortlet truth).
class _FeaturedCard extends StatelessWidget {
  final Map<String, dynamic> hero;
  final VoidCallback onOpen;
  const _FeaturedCard({required this.hero, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final photo = hero['cover_url'] ?? hero['first_photo'];
    return GestureDetector(
      onTap: onOpen,
      child: Container(
        height: 300,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          color: ShortlefyColors.bone,
          image: photo != null ? DecorationImage(image: NetworkImage(photo), fit: BoxFit.cover) : null,
        ),
        padding: const EdgeInsets.all(14),
        child: Column(children: [
          Row(children: [
            PhotoChip(icon: Icons.verified, label: (hero['booking_mode'] == 'instant') ? 'Instant Book' : 'Verified Stay'),
            const Spacer(),
            PhotoArrowButton(onTap: onOpen),
          ]),
          const Spacer(),
          GlassPanel(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            radius: 20,
            child: Row(children: [
              _miniStat(Icons.bed_outlined, 'Rooms', '${hero['bedroom_count'] ?? 0} Bed'),
              _miniStat(Icons.bathtub_outlined, 'Baths', '${hero['bathroom_count'] ?? 0} Bath'),
              _miniStat(Icons.people_outline, 'Sleeps', '${hero['max_guests'] ?? 0} Guests'),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _miniStat(IconData icon, String caption, String value) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 18, color: ShortlefyColors.ink),
          Text(caption, style: const TextStyle(fontSize: 11, color: Colors.grey)),
          Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: ShortlefyColors.ink)),
        ]),
      );
}

/// Horizontal recommendation card (reference): rounded photo, title, price, area.
class _RailCard extends StatelessWidget {
  final Map<String, dynamic> p;
  final VoidCallback onOpen;
  const _RailCard({required this.p, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final photo = p['cover_url'] ?? p['first_photo'];
    return GestureDetector(
      onTap: onOpen,
      child: Container(
        width: 250,
        margin: const EdgeInsets.only(right: 12),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22)),
        child: Row(children: [
          Container(
            width: 96,
            height: 130,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              color: ShortlefyColors.bone,
              image: photo != null ? DecorationImage(image: NetworkImage(photo), fit: BoxFit.cover) : null,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(p['title'] ?? '', maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: ShortlefyColors.ink)),
            Text('₦${((p['base_nightly_rate_kobo'] ?? 0) / 100).toStringAsFixed(0)}',
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: ShortlefyColors.ink, fontFeatures: [FontFeature.tabularFigures()])),
            Row(children: [
              const Icon(Icons.location_on_outlined, size: 13, color: Colors.grey),
              Expanded(child: Text('${p['neighborhood'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: Colors.grey))),
            ]),
          ])),
        ]),
      ),
    );
  }
}
