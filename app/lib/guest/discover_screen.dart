import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:shortlefy_ui/shortlefy_ui.dart';
import '../core/providers.dart';
import 'property_detail_screen.dart';

// Discover (§7.2): admin-curated collections carousel (GET /collections) + search
// with destination/dates/guests/price/type params + glass filter sheet.
// Only active/verified inventory (server-enforced).
class DiscoverScreen extends ConsumerStatefulWidget {
  const DiscoverScreen({super.key});
  @override ConsumerState<DiscoverScreen> createState() => _DiscoverState();
}

class _DiscoverState extends ConsumerState<DiscoverScreen> {
  List<dynamic> results = [];
  List<dynamic> collections = [];
  bool loading = true;
  final searchCtl = TextEditingController();
  final inCtl = TextEditingController(text: '2026-11-01');
  final outCtl = TextEditingController(text: '2026-11-03');
  final guestsCtl = TextEditingController(text: '2');
  final maxPriceCtl = TextEditingController();
  String? propType;
  bool mapView = false;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() => loading = true);
    try {
      final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
      collections = await api.get('/collections') as List? ?? [];
      final q = <String, String>{};
      if (guestsCtl.text.isNotEmpty) q['guests'] = guestsCtl.text;
      if (maxPriceCtl.text.isNotEmpty) q['max_price_kobo'] = (double.parse(maxPriceCtl.text) * 100).toInt().toString();
      if (propType != null) q['property_type'] = propType!;
      final qs = q.entries.map((e) => '${e.key}=${Uri.encodeComponent(e.value)}').join('&');
      results = await api.get('/properties/search${qs.isEmpty ? '' : '?$qs'}') as List? ?? [];
    } catch (_) { results = []; } finally { if (mounted) setState(() => loading = false); }
  }

  void _openFilters() {
    showModalBottomSheet(context: context, backgroundColor: Colors.transparent, builder: (ctx) => GlassPanel(child: Column(mainAxisSize: MainAxisSize.min, children: [
      TextField(controller: maxPriceCtl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Max price ₦/night')),
      DropdownButton<String>(value: propType, hint: const Text('Property type'), items: const [DropdownMenuItem(value: 'apartment', child: Text('Apartment')), DropdownMenuItem(value: 'studio', child: Text('Studio')), DropdownMenuItem(value: 'duplex', child: Text('Duplex')), DropdownMenuItem(value: 'hotel_room', child: Text('Hotel room')), DropdownMenuItem(value: 'penthouse', child: Text('Penthouse')), DropdownMenuItem(value: 'villa', child: Text('Villa'))], onChanged: (v) => setState(() => propType = v)),
      ShortlefyButton(label: 'Apply', onPressed: () { Navigator.pop(ctx); _load(); }),
    ])));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Discover', style: ShortlefyType.titleSerif(context, size: 24))),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(16), children: [
              SizedBox(height: 120, child: ListView(scrollDirection: Axis.horizontal, children: [
                for (final c in collections)
                  Container(width: 240, margin: const EdgeInsets.only(right: 12), padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: ShortlefyColors.obsidian, borderRadius: BorderRadius.circular(16)),
                    child: Text(c['title'] ?? '', style: const TextStyle(color: ShortlefyColors.champagneGold, fontFamily: 'Fraunces', fontSize: 17))),
              ])),
              const SizedBox(height: 8),
              TextField(controller: searchCtl, decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'City or neighborhood'), onSubmitted: (_) => _load()),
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
                          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PropertyDetailScreen(id: p['id'], checkIn: inCtl.text, checkOut: outCtl.text, guests: int.tryParse(guestsCtl.text) ?? 2)))),
                  },
                )),
              if (!mapView)
                for (final p in results)
                PropertyCard(
                  title: p['title'] ?? '', neighborhood: p['neighborhood'] ?? '',
                  priceLabel: '₦${((p['base_nightly_rate_kobo'] ?? 0) / 100).toStringAsFixed(0)}/night',
                  imageUrl: p['cover_url'] ?? p['first_photo'],
                  rating: (p['average_rating'] as num?)?.toDouble(), reviewCount: p['review_count'] as int?,
                  bookingModeLabel: (p['booking_mode'] == 'instant') ? 'Instant Book' : 'Request to Book',
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PropertyDetailScreen(id: p['id'], checkIn: inCtl.text, checkOut: outCtl.text, guests: int.tryParse(guestsCtl.text) ?? 2))),
                ),
            ]),
    );
  }
}
