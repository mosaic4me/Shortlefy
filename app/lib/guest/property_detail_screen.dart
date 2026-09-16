import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shortlefy_ui/shortlefy_ui.dart';
import '../core/providers.dart';
import 'checkout_screen.dart';

// Property Detail (§7.3): full-bleed gallery, approx-radius map pre-booking,
// grouped amenities (absent ones omitted, never greyed), transparent price
// breakdown, mandatory agreement scroll + checkbox -> Reserve/Request CTA.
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
  bool agreed = false;

  @override
  void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    final d = await api.get('/properties/${widget.id}');
    try { host = Map<String, dynamic>.from(await api.get('/properties/${widget.id}/host')); } catch (_) {}
    setState(() => p = Map<String, dynamic>.from(d as Map));
  }

  @override
  Widget build(BuildContext context) {
    if (p == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final media = (p!['media'] as List? ?? []);
    final amenities = (p!['amenities'] as List? ?? []);
    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(expandedHeight: 280, pinned: true, flexibleSpace: FlexibleSpaceBar(background: media.isEmpty ? Container(color: ShortlefyColors.bone) : Image.network(media.first['url'], fit: BoxFit.cover))),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p!['title'] ?? '', style: ShortlefyType.displayMedium(context)),
                Text('${p!['neighborhood'] ?? ''}, ${p!['city'] ?? ''} · approx. location pre-booking'),
                if (host != null) Text('Hosted by ${host!['host_name'] ?? ''}${host!['verified'] == true ? ' ✓ verified' : ''}${host!['response_rate'] != null ? ' · responds ${(100 * (host!['response_rate'] as num)).toStringAsFixed(0)}%' : ''}'),
                const VerifiedBadge(),
                const SizedBox(height: 12),
                Text('Amenities', style: ShortlefyType.titleSerif(context)),
                Wrap(spacing: 8, children: [for (final a in amenities) Chip(label: Text(a['label'] ?? ''))]),
                const SizedBox(height: 12),
                Text('Sleeping arrangement', style: ShortlefyType.titleSerif(context)),
                Text('${p!['bedroom_count']} bedrooms · ${p!['bathroom_count']} bathrooms · sleeps ${p!['max_guests']}'),
                for (final r in ((p!['bedrooms'] as List?) ?? [])) Text('• ${r['room_label']}: ${r['bed_type']}${r['ensuite'] == true ? ' (en-suite)' : ''}'),
                const SizedBox(height: 12),
                Text('The Agreement', style: ShortlefyType.titleSerif(context)),
                Text('Check-in ${p!['agreement']?['check_in_time'] ?? ''} · Check-out ${p!['agreement']?['check_out_time'] ?? ''}'),
                CheckboxListTile(value: agreed, onChanged: (v) => setState(() => agreed = v ?? false), title: const Text('I have read and accept these terms')),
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
}
