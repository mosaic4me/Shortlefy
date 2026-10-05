import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
  List<dynamic> similar = [];
  bool agreed = false;
  bool failed = false;
  bool isSaved = false;
  int photoIndex = 0;
  final _galleryCtl = PageController();

  @override
  void initState() { super.initState(); _load(); }

  @override
  void dispose() { _galleryCtl.dispose(); super.dispose(); }

  Future<void> _load() async {
    setState(() => failed = false);
    try {
      final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
      final d = await api.get('/properties/${widget.id}').timeout(const Duration(seconds: 20));
      try { host = Map<String, dynamic>.from(await api.get('/properties/${widget.id}/host').timeout(const Duration(seconds: 15))); } catch (_) {}
      try { reviews = await api.get('/reviews/property/${widget.id}').timeout(const Duration(seconds: 15)) as List? ?? []; } catch (_) {}
      if (!mounted) return;
      setState(() { p = Map<String, dynamic>.from(d as Map); });
      _loadSimilar();
    } catch (_) {
      if (!mounted) return;
      setState(() => failed = true);
    }
  }

  // Similar stays (§7.3): same-city inventory, self excluded, never mocked.
  Future<void> _loadSimilar() async {
    try {
      final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
      final city = (p?['city'] ?? '') as String;
      final found = await api.get('/properties/search?city=${Uri.encodeComponent(city)}').timeout(const Duration(seconds: 15)) as List? ?? [];
      if (!mounted) return;
      setState(() => similar = found.where((e) => '${e['id']}' != widget.id).take(6).toList());
    } catch (_) {}
  }

  // Share sheet: stay summary as copyable text (no dead icon, no fake links).
  Future<void> _shareStay() async {
    final price = '₦${(((p!['base_nightly_rate_kobo'] ?? 0) as num) / 100).toStringAsFixed(0)}/night';
    final text = '${p!['title'] ?? 'Shortlefy stay'} — ${p!['neighborhood'] ?? ''}, ${p!['city'] ?? ''} · $price · sleeps ${p!['max_guests'] ?? ''}';
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Stay details copied — paste anywhere to share.')));
  }

  // Wishlist board picker: choose the board instead of silently using the first.
  Future<void> _saveToWishlist() async {
    if (ref.read(sessionProvider) == null) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Sign in to save stays to your wishlist.')));
      return;
    }
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    List boards = [];
    try { boards = await api.get('/wishlist/boards') as List? ?? []; } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      return;
    }
    if (!mounted) return;
    if (boards.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Create a board in Wishlist first, then save this stay.')));
      return;
    }
    final picked = await showModalBottomSheet<Map<String, dynamic>?>(context: context, backgroundColor: Colors.transparent,
      builder: (ctx) => GlassPanel(child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('Save to board', style: ShortlefyType.headline(context, size: 18)),
        const SizedBox(height: 8),
        for (final b in boards)
          ListTile(
            leading: Container(width: 40, height: 40,
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), color: ShortlefyColors.mist),
              child: const Icon(Icons.favorite_border, color: ShortlefyColors.maroon)),
            title: Text('${b['title'] ?? 'Board'}'),
            onTap: () => Navigator.pop(ctx, Map<String, dynamic>.from(b as Map)),
          ),
      ])));
    if (picked == null) return;
    try {
      await api.post("/wishlist/boards/${picked['id']}/items", {'property_id': widget.id});
      if (mounted) { setState(() => isSaved = true); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Saved to ${picked['title']}.'))); }
    } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'))); }
  }

  Future<void> _contactHost() async {    // Schedule = open a real host thread (tour questions, date checks). Never a
    // fake booking — conversations resolve the owner server-side.
    if (ref.read(sessionProvider) == null) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Sign in to message your host.')));
      return;
    }
    if (host?['owner_profile_id'] == null) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Host contact unavailable for this stay.')));
      return;
    }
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
      body: RefreshIndicator(
        onRefresh: _load,
        color: ShortlefyColors.maroon,
        backgroundColor: Colors.white,
        child: CustomScrollView(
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
                          itemBuilder: (_, i) {
                            final m = Map<String, dynamic>.from(media[i] as Map? ?? {});
                            final url = (m['url'] ?? '') as String;
                            if (url.isEmpty) return Container(color: ShortlefyColors.bone);
                            if (m['media_type'] == 'video') {
                              return _TourPlayer(url: url, label: 'Watch tour · ${m['duration_seconds'] ?? '?'}s');
                            }
                            return Image.network(url, fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => Container(color: ShortlefyColors.bone));
                          },
                        ),
                ),
              ),
              Positioned(
                top: 52, left: 20, right: 20,
                child: Row(children: [
                  PhotoCircleButton(icon: Icons.arrow_back, onTap: () => Navigator.pop(context)),
                  const Spacer(),
                  PhotoCircleButton(icon: isSaved ? Icons.favorite : Icons.favorite_border, onTap: _saveToWishlist),
                  const SizedBox(width: 8),
                  PhotoCircleButton(icon: Icons.share_outlined, onTap: _shareStay),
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
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
                    child: Row(children: [
                      Container(width: 52, height: 52,
                        decoration: const BoxDecoration(shape: BoxShape.circle, color: ShortlefyColors.maroon),
                        alignment: Alignment.center,
                        child: Text((host!['host_name'] ?? 'H').toString().isNotEmpty ? (host!['host_name'] as String).substring(0, 1).toUpperCase() : 'H',
                            style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800))),
                      const SizedBox(width: 12),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Flexible(child: Text('Hosted by ${host!['host_name'] ?? 'Host'}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: ShortlefyColors.ink))),
                          const SizedBox(width: 6),
                          const VerifiedBadge(),
                        ]),
                        const SizedBox(height: 2),
                        Text(_hostSince(host),
                            style: const TextStyle(fontSize: 12, color: Colors.grey)),
                        if (host!['response_rate'] != null) Text('${(100 * (host!['response_rate'] as num)).toStringAsFixed(0)}% response rate', style: const TextStyle(fontSize: 12, color: Colors.grey)),
                      ])),
                    ]),
                  ),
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
                TextButton(onPressed: _saveToWishlist, child: Text(isSaved ? 'Saved ♥ — tap to move boards' : 'Save to wishlist')),
                const SizedBox(height: 14),
                // Similar stays (§7.3): same-city inventory, self excluded.
                if (similar.isNotEmpty) ...[
                  const SectionHeader(title: 'Similar stays nearby'),
                  const SizedBox(height: 10),
                  SizedBox(height: 210, child: ListView(scrollDirection: Axis.horizontal, children: [
                    for (final s in similar)
                      GestureDetector(
                        onTap: () => Navigator.pushReplacement(context, MaterialPageRoute(
                            builder: (_) => PropertyDetailScreen(id: '${s['id']}', checkIn: widget.checkIn, checkOut: widget.checkOut, guests: widget.guests))),
                        child: Container(width: 160, margin: const EdgeInsets.only(right: 12),
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Container(height: 120,
                              decoration: BoxDecoration(
                                borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
                                color: ShortlefyColors.bone,
                                image: ((s['cover_url'] ?? s['first_photo']) != null)
                                    ? DecorationImage(image: NetworkImage(s['cover_url'] ?? s['first_photo']), fit: BoxFit.cover)
                                    : null,
                              )),
                            Padding(padding: const EdgeInsets.all(10), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('${s['title'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: ShortlefyColors.ink)),
                              Text('₦${(((s['base_nightly_rate_kobo'] ?? 0) as num) / 100).toStringAsFixed(0)}/night',
                                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: ShortlefyColors.ink, fontFeatures: [FontFeature.tabularFigures()])),
                            ])),
                          ])),
                      ),
                  ])),
                ],
              ]),
            ),
          ),
        ],
        ),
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

  // "Host since YYYY" from whichever timestamp the API returns (created_at /
  // host_since / verified_at). Falls back to a trust line when absent.
  String _hostSince(Map<String, dynamic>? h) {
    if (h == null) return 'Verified Shortlefy host';
    for (final k in const ['host_since', 'created_at', 'verified_at', 'member_since']) {
      final v = h[k];
      if (v is String && v.length >= 4) {
        final year = RegExp(r'\d{4}').firstMatch(v)?.group(0);
        if (year != null) return 'Hosting since $year';
      }
    }
    return 'Verified Shortlefy host';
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
    if (widget.url.isEmpty) { _error = 'no tour uploaded'; return; }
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
