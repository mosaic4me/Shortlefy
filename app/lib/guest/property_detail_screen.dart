import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:shortlefy_ui/shortlefy_ui.dart';
import 'package:video_player/video_player.dart';
import '../core/providers.dart';
import 'checkout_screen.dart';

// Property Detail (§7.3) on the reference standard: full-bleed rounded photo
// header with circle overlays, serif title + tabular price, location + gold
// rating, stat trio (rooms/baths/sleeps — shortlet truth, not area/parking),
// preview strip, descriptions, grouped amenities, scroll-through agreement,
// verified reviews. Bottom: hollow Schedule (contacts host) + solid Book Now.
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
  bool failed = false;
  int photoIndex = 0;
  final _galleryCtl = PageController();

  @override
  void initState() { super.initState(); _load(); }

  @override
  void dispose() { _galleryCtl.dispose(); super.dispose(); }

  Future<void> _load() async {
    try {
      final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
      final d = await api.get('/properties/${widget.id}');
      try { host = Map<String, dynamic>.from(await api.get('/properties/${widget.id}/host')); } catch (_) {}
      try { reviews = await api.get('/reviews/property/${widget.id}') as List? ?? []; } catch (_) {}
      if (!mounted) return;
      setState(() { p = Map<String, dynamic>.from(d as Map); failed = false; });
    } catch (_) {
      if (!mounted) return;
      setState(() => failed = true);
    }
  }

  Future<void> _contactHost() async {
    // Schedule = open a real host thread (tour questions, date checks). Never a
    // fake booking — conversations resolve the owner server-side.
    if (host?['owner_profile_id'] == null) return;
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    try {
      await api.post('/conversations', {'owner_profile_id': host!['owner_profile_id']});
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Thread ready — open Inbox to chat with your host.')));
    } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'))); }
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
    if (p == null) {
      return Scaffold(
        backgroundColor: ShortlefyColors.canvas,
        appBar: AppBar(leading: BackButton(onPressed: () => Navigator.pop(context))),
        body: Center(child: failed
            ? Column(mainAxisSize: MainAxisSize.min, children: [
                const Text('Couldn’t load this stay.', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                const Text('Check your connection and retry.', style: TextStyle(color: Colors.grey)),
                const SizedBox(height: 12),
                ShortlefyButton(label: 'Retry', onPressed: () { setState(() => failed = false); _load(); }),
              ])
            : const CircularProgressIndicator()),
      );
    }
    final media = (p!['media'] as List? ?? []);
    final amenities = (p!['amenities'] as List? ?? []);
    final isInstant = p!['booking_mode'] == 'instant';
    final rating = (p!['average_rating'] as num?)?.toDouble();
    return Scaffold(
      backgroundColor: ShortlefyColors.canvas,
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Stack(children: [
              ClipRRect(
                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
                child: SizedBox(
                  height: 380,
                  width: double.infinity,
                  child: media.isEmpty
                      ? Container(color: ShortlefyColors.bone)
                      : PageView.builder(
                          controller: _galleryCtl,
                          itemCount: media.length,
                          onPageChanged: (i) => setState(() => photoIndex = i),
                          itemBuilder: (_, i) => media[i]['media_type'] == 'video'
                              ? _TourPlayer(url: media[i]['url'] ?? '', label: 'Watch tour · ${media[i]['duration_seconds'] ?? '?'}s')
                              : Image.network(media[i]['url'], fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => Container(color: ShortlefyColors.bone)),
                        ),
                ),
              ),
              Positioned(
                top: 52, left: 20, right: 20,
                child: Row(children: [
                  PhotoCircleButton(icon: Icons.arrow_back, onTap: () => Navigator.pop(context)),
                  const Spacer(),
                  PhotoCircleButton(icon: Icons.more_vert, onTap: () {}),
                ]),
              ),
              if (media.length > 1)
                Positioned(bottom: 14, left: 0, right: 0,
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    for (var i = 0; i < media.length; i++)
                      Container(width: 8, height: 8, margin: const EdgeInsets.symmetric(horizontal: 3),
                        decoration: BoxDecoration(shape: BoxShape.circle, color: i == photoIndex ? ShortlefyColors.maroon : Colors.white70)),
                  ])),
            ]),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: Text(p!['title'] ?? '', style: ShortlefyType.headline(context, size: 22))),
                  Text('₦${((p!['base_nightly_rate_kobo'] ?? 0) / 100).toStringAsFixed(2)}',
                      style: ShortlefyType.price(context, size: 20)),
                ]),
                const SizedBox(height: 4),
                Row(children: [
                  const Icon(Icons.location_on_outlined, size: 15, color: Colors.grey),
                  Text('${p!['neighborhood'] ?? ''}, ${p!['city'] ?? ''}', style: const TextStyle(fontSize: 13, color: Colors.grey)),
                  const SizedBox(width: 10),
                  if (rating != null)
                    Row(children: [
                      const Icon(Icons.star, size: 15, color: ShortlefyColors.maroon),
                      Text(' ${rating.toStringAsFixed(1)}/5', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ShortlefyColors.ink)),
                    ]),
                ]),
                const SizedBox(height: 14),
                StatTrio(tiles: [
                  StatTile(icon: Icons.bed_outlined, caption: 'Rooms', value: '${p!['bedroom_count'] ?? 0} Bed'),
                  StatTile(icon: Icons.bathtub_outlined, caption: 'Baths', value: '${p!['bathroom_count'] ?? 0} Bath'),
                  StatTile(icon: Icons.people_outline, caption: 'Sleeps', value: '${p!['max_guests'] ?? 0} Guests'),
                ]),
                const SizedBox(height: 18),
                const SectionHeader(title: 'Preview'),
                const SizedBox(height: 10),
                SizedBox(height: 110, child: ListView(scrollDirection: Axis.horizontal, children: [
                  for (var i = 0; i < media.length; i++)
                    GestureDetector(
                      onTap: () => _galleryCtl.animateToPage(i, duration: const Duration(milliseconds: 300), curve: Curves.easeOut),
                      child: Container(width: 130, margin: const EdgeInsets.only(right: 10),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          color: ShortlefyColors.bone,
                          image: media[i]['media_type'] == 'photo' && media[i]['url'] != null
                              ? DecorationImage(image: NetworkImage(media[i]['url']), fit: BoxFit.cover)
                              : null,
                        ),
                        child: media[i]['media_type'] != 'photo'
                            ? const Center(child: Icon(Icons.play_circle_fill, color: Colors.white, size: 32))
                            : null),
                    ),
                ])),
                const SizedBox(height: 18),
                const SectionHeader(title: 'Descriptions'),
                const SizedBox(height: 6),
                Text(p!['description'] ?? '', style: ShortlefyType.body(context)),
                const SizedBox(height: 14),
                if (p!['approx_lat'] != null)
                  SizedBox(height: 180, child: ClipRRect(borderRadius: BorderRadius.circular(20), child: GoogleMap(
                    initialCameraPosition: CameraPosition(target: LatLng((p!['approx_lat'] as num).toDouble(), (p!['approx_lng'] as num).toDouble()), zoom: 13),
                    markers: {Marker(markerId: const MarkerId('approx'), position: LatLng((p!['approx_lat'] as num).toDouble(), (p!['approx_lng'] as num).toDouble()))},
                    zoomControlsEnabled: false,
                  ))),
                if (host != null) ...[
                  const SizedBox(height: 10),
                  Row(children: [
                    Text('Hosted by ${host!['host_name'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w600, color: ShortlefyColors.ink)),
                    const SizedBox(width: 6),
                    const VerifiedBadge(),
                    if (host!['response_rate'] != null) Text(' · ${(100 * (host!['response_rate'] as num)).toStringAsFixed(0)}% response', style: const TextStyle(fontSize: 12, color: Colors.grey)),
                  ]),
                ],
                const SizedBox(height: 14),
                const SectionHeader(title: 'Amenities'),
                const SizedBox(height: 6),
                for (final entry in _grouped(amenities).entries)
                  Padding(padding: const EdgeInsets.only(bottom: 6), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(entry.key, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                    Wrap(spacing: 8, children: [for (final a in entry.value) Chip(label: Text(a['label'] ?? ''))]),
                  ])),
                const SizedBox(height: 10),
                Text('Sleeping: ${p!['bedroom_count']} bedrooms · ${p!['bathroom_count']} bathrooms · sleeps ${p!['max_guests']}',
                    style: const TextStyle(color: Colors.grey, fontSize: 13)),
                for (final r in ((p!['bedrooms'] as List?) ?? [])) Text('• ${r['room_label']}: ${r['bed_type']}${r['ensuite'] == true ? ' (en-suite)' : ''}', style: const TextStyle(fontSize: 13)),
                const SizedBox(height: 14),
                const SectionHeader(title: 'House Agreement'),
                Text('Check-in ${p!['agreement']?['check_in_time'] ?? ''} · Check-out ${p!['agreement']?['check_out_time'] ?? ''}', style: const TextStyle(fontSize: 13, color: Colors.grey)),
                const SizedBox(height: 8),
                Container(height: 140, padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(border: Border.all(color: ShortlefyColors.bone), borderRadius: BorderRadius.circular(12)),
                  child: SingleChildScrollView(child: Text(_agreementText(), style: const TextStyle(fontSize: 13)))),
                CheckboxListTile(value: agreed, onChanged: (v) => setState(() => agreed = v ?? false), title: const Text('I have read and accept these terms')),
                const SizedBox(height: 6),
                SectionHeader(title: 'Reviews (${reviews.length} verified stays)'),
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
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
          child: Row(children: [
            ShortlefyPill(label: 'Schedule', primary: false, onPressed: _contactHost),
            const SizedBox(width: 12),
            ShortlefyPill(
              label: isInstant ? 'Book Now' : 'Request to Book',
              onPressed: agreed ? () => Navigator.push(context, MaterialPageRoute(builder: (_) => CheckoutScreen(property: p!, checkIn: widget.checkIn, checkOut: widget.checkOut, guests: widget.guests))) : null,
            ),
          ]),
        ),
      ),
    );
  }

  String _agreementText() {    final a = p!['agreement'];
    if (a == null) return 'No agreement on file.';
    final rules = ((a['house_rules'] as List?) ?? []).map((r) => '• ${r['label'] ?? r['code'] ?? r}').join('\n');
    return '$rules\n${a['utility_terms'] ?? ''}\n${a['custom_clauses'] ?? ''}\nDamage deposit: ${a['damage_deposit_kobo'] ?? 0} kobo';
  }
}

/// Walkthrough tour player (§7.3 "Watch tour"): streams the owner's reel with
/// tap-to-play/pause. Playback errors surface inline, never a dead tile.
class _TourPlayer extends StatefulWidget {
  final String url;
  final String label;
  const _TourPlayer({required this.url, required this.label});

  @override
  State<_TourPlayer> createState() => _TourPlayerState();
}

class _TourPlayerState extends State<_TourPlayer> {
  VideoPlayerController? _ctl;
  String? _error;

  @override
  void initState() {
    super.initState();
    _ctl = VideoPlayerController.networkUrl(Uri.parse(widget.url))
      ..initialize().then((_) { if (mounted) setState(() {}); }).catchError((e) {
        if (mounted) setState(() => _error = '$e');
      });
  }

  @override
  void dispose() { _ctl?.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Container(color: ShortlefyColors.navy,
        child: Center(child: Text('Tour unavailable\n$_error', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 12))));
    }
    final c = _ctl;
    if (c == null || !c.value.isInitialized) {
      return Container(color: ShortlefyColors.navy,
        child: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
          const CircularProgressIndicator(color: ShortlefyColors.maroon),
          const SizedBox(height: 8),
          Text(widget.label, style: const TextStyle(color: Colors.white)),
        ])));
    }
    return GestureDetector(
      onTap: () => setState(() => c.value.isPlaying ? c.pause() : c.play()),
      child: Stack(fit: StackFit.expand, children: [
        FittedBox(fit: BoxFit.cover, child: SizedBox(width: c.value.size.width, height: c.value.size.height, child: VideoPlayer(c))),
        if (!c.value.isPlaying)
          const Center(child: Icon(Icons.play_circle_fill, color: Colors.white, size: 56)),
        Positioned(left: 12, bottom: 12,
          child: Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(14)),
            child: Text(widget.label, style: const TextStyle(color: Colors.white, fontSize: 12)))),
      ]),
    );
  }
}
