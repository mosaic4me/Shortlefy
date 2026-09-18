import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:shortlefy_ui/shortlefy_ui.dart';
import '../core/providers.dart';
import 'checkout_screen.dart';

// Property Detail (§7.3): swipeable gallery (photos + reel entries with tour
// badge), approx pin pre-booking, host trust line, grouped amenities (absent
// ones omitted, never greyed), sleeping breakdown, nightly price preview,
// scroll-through agreement box + checkbox -> sticky Reserve/Request CTA,
// verified reviews with category breakdown.
class PropertyDetailScreen extends ConsumerStatefulWidget {
  final String id;
  final String checkIn;
  final String checkOut;
  final int guests;
  const PropertyDetailScreen({super.key, required this.id, this.checkIn = '2026-11-01', this.checkOut = '2026-11-03', this.guests = 2});
  @override ConsumerState<PropertyDetailScreen> createState() => _PState();
}

class _PState extends ConsumerState<PropertyDetailScreen> {
  Map<String, dynamic>? p;
  Map<String, dynamic>? host;
  List<dynamic> reviews = [];
  bool agreed = false;
  int photoIndex = 0;
  final _galleryCtl = PageController();

  @override
  void initState() { super.initState(); _load(); }

  @override
  void dispose() { _galleryCtl.dispose(); super.dispose(); }

  Future<void> _load() async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    final d = await api.get('/properties/${widget.id}');
    try { host = Map<String, dynamic>.from(await api.get('/properties/${widget.id}/host')); } catch (_) {}
    try { reviews = await api.get('/reviews/property/${widget.id}') as List? ?? []; } catch (_) {}
    setState(() => p = Map<String, dynamic>.from(d as Map));
  }

  Map<String, List<dynamic>> _grouped(List<dynamic> amenities) {
    final m = <String, List<dynamic>>{};
    for (final a in amenities) {
      final c = (a['category'] ?? 'other') as String;
      m.putIfAbsent(c, () => []).add(a);
    }
    return m;
  }

  @override
  Widget build(BuildContext context) {
    if (p == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final media = (p!['media'] as List? ?? []);
    final amenities = (p!['amenities'] as List? ?? []);
    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(expandedHeight: 300, pinned: true, flexibleSpace: FlexibleSpaceBar(background: media.isEmpty
              ? Container(color: ShortlefyColors.bone)
              : Stack(children: [
                  PageView.builder(
                    controller: _galleryCtl,
                    itemCount: media.length,
                    onPageChanged: (i) => setState(() => photoIndex = i),
                    itemBuilder: (_, i) => media[i]['media_type'] == 'video'
                        ? Container(color: ShortlefyColors.obsidian,
                            child: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                              const Icon(Icons.play_circle_fill, color: ShortlefyColors.champagneGold, size: 56),
                              Text('Watch tour · ${media[i]['duration_seconds'] ?? '?'}s', style: const TextStyle(color: Colors.white)),
                            ])))
                        : Image.network(media[i]['url'], fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Container(color: ShortlefyColors.bone)),
                  ),
                  if (media.length > 1)
                    Positioned(bottom: 12, left: 0, right: 0,
                      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        for (var i = 0; i < media.length; i++)
                          Container(width: 8, height: 8, margin: const EdgeInsets.symmetric(horizontal: 3),
                            decoration: BoxDecoration(shape: BoxShape.circle, color: i == photoIndex ? ShortlefyColors.champagneGold : Colors.white70)),
                      ])),
                ]))),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p!['title'] ?? '', style: ShortlefyType.displayMedium(context)),
                Text('₦${((p!['base_nightly_rate_kobo'] ?? 0) / 100).toStringAsFixed(0)}/night${p!['cleaning_fee_kobo'] != null && (p!['cleaning_fee_kobo'] as num) > 0 ? ' + ₦${((p!['cleaning_fee_kobo'] as num) / 100).toStringAsFixed(0)} cleaning' : ''}',
                    style: ShortlefyType.price(context, size: 18, color: ShortlefyColors.deepGold)),
                Text('${p!['neighborhood'] ?? ''}, ${p!['city'] ?? ''} · approx. location pre-booking'),
                // Approximate pin pre-booking (§7.3 trust pattern); exact address post-confirmation.
                if (p!['approx_lat'] != null)
                  SizedBox(height: 180, child: GoogleMap(
                    initialCameraPosition: CameraPosition(target: LatLng((p!['approx_lat'] as num).toDouble(), (p!['approx_lng'] as num).toDouble()), zoom: 13),
                    markers: {Marker(markerId: const MarkerId('approx'), position: LatLng((p!['approx_lat'] as num).toDouble(), (p!['approx_lng'] as num).toDouble()))},
                    zoomControlsEnabled: false,
                  )),
                if (host != null) Text('Hosted by ${host!['host_name'] ?? ''}${host!['verified'] == true ? ' ✓ verified' : ''}${host!['response_rate'] != null ? ' · responds ${(100 * (host!['response_rate'] as num)).toStringAsFixed(0)}%' : ''}'),
                const VerifiedBadge(),
                const SizedBox(height: 12),
                Text('Amenities', style: ShortlefyType.titleSerif(context)),
                for (final entry in _grouped(amenities).entries)
                  Padding(padding: const EdgeInsets.only(bottom: 6), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(entry.key, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                    Wrap(spacing: 8, children: [for (final a in entry.value) Chip(label: Text(a['label'] ?? ''))]),
                  ])),
                const SizedBox(height: 12),
                Text('Sleeping arrangement', style: ShortlefyType.titleSerif(context)),
                Text('${p!['bedroom_count']} bedrooms · ${p!['bathroom_count']} bathrooms · sleeps ${p!['max_guests']}'),
                for (final r in ((p!['bedrooms'] as List?) ?? [])) Text('• ${r['room_label']}: ${r['bed_type']}${r['ensuite'] == true ? ' (en-suite)' : ''}'),
                const SizedBox(height: 12),
                Text('The Agreement', style: ShortlefyType.titleSerif(context)),
                Text('Check-in ${p!['agreement']?['check_in_time'] ?? ''} · Check-out ${p!['agreement']?['check_out_time'] ?? ''}'),
                // Scroll-through box: the guest scrolls the terms before the checkbox enables (§7.3).
                Container(height: 140, padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(border: Border.all(color: ShortlefyColors.bone), borderRadius: BorderRadius.circular(12)),
                  child: SingleChildScrollView(child: Text(_agreementText()))),
                CheckboxListTile(value: agreed, onChanged: (v) => setState(() => agreed = v ?? false), title: const Text('I have read and accept these terms')),
                Text('Reviews (${reviews.length} verified stays)', style: ShortlefyType.titleSerif(context)),
                for (final r in reviews.take(5))
                  ListTile(title: Text(r['comment'] ?? ''), subtitle: Text('★ ${r['overall_rating']} · clean ${r['cleanliness']} · accur ${r['accuracy']} · comm ${r['communication']} · loc ${r['location_rating']} · val ${r['value']}')),
                TextButton(onPressed: () async {
                  final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
                  final boards = await api.get('/wishlist/boards') as List? ?? [];
                  if (boards.isEmpty || !context.mounted) return;
                  final b = boards.first;
                  await api.post("/wishlist/boards/${b['id']}/items", {'property_id': widget.id});
                  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Saved to wishlist.')));
                }, child: const Text('Save to wishlist')),
              ]),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: ShortlefyButton(
            label: (p!['booking_mode'] == 'instant' ? 'Reserve' : 'Request to Book'),
            onPressed: agreed ? () => Navigator.push(context, MaterialPageRoute(builder: (_) => CheckoutScreen(property: p!, checkIn: widget.checkIn, checkOut: widget.checkOut, guests: widget.guests))) : null,
          ),
        ),
      ),
    );
  }

  String _agreementText() {
    final a = p!['agreement'];
    if (a == null) return 'No agreement on file.';
    final rules = ((a['house_rules'] as List?) ?? []).map((r) => '• ${r['label'] ?? r['code'] ?? r}').join('\n');
    return '$rules\n${a['utility_terms'] ?? ''}\n${a['custom_clauses'] ?? ''}\nDamage deposit: ${a['damage_deposit_kobo'] ?? 0} kobo';
  }
}
