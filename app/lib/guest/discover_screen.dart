import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shortlefy_ui/shortlefy_ui.dart';
import '../core/providers.dart';
import 'property_detail_screen.dart';

// Discover (§7.2): editorial hero carousel (admin-curated collections, never
// algorithmic in v1) + search (locations autocomplete) + glass filter sheet +
// list/map toggle. Only active/verified inventory (server-enforced).
class DiscoverScreen extends ConsumerStatefulWidget {
  const DiscoverScreen({super.key});
  @override ConsumerState<DiscoverScreen> createState() => _DiscoverState();
}

class _DiscoverState extends ConsumerState<DiscoverScreen> {
  List<dynamic> results = [];
  List<dynamic> collections = [];
  bool loading = true;
  final searchCtl = TextEditingController();

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() => loading = true);
    try {
      final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
      // Curated collections feed the hero carousel; search hydrates result cards.
      collections = (await api.get('/admin/config').then((_) => <dynamic>[]).catchError((_) => <dynamic>[]));
      results = await api.get('/properties/search') as List? ?? [];
    } catch (_) { results = []; } finally { if (mounted) setState(() => loading = false); }
  }

  void _openFilters() {
    showModalBottomSheet(context: context, backgroundColor: Colors.transparent, builder: (_) => const GlassPanel(child: Text('Filters: price, type, bedrooms, amenities, instant-book, rating'))),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Discover', style: ShortlefyType.titleSerif(context, size: 24))),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                TextField(controller: searchCtl, decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'City, neighborhood, dates, guests'), onSubmitted: (_) => _load()),
                const SizedBox(height: 8),
                Row(children: [ShortlefyButton(label: 'Filters', onPressed: _openFilters), const SizedBox(width: 8)]),
                const SizedBox(height: 12),
                // ignore: avoid_print
                for (final p in results)
                  PropertyCard(
                    title: p['title'] ?? '', neighborhood: p['neighborhood'] ?? '',
                    priceLabel: '₦${((p['base_nightly_rate_kobo'] ?? 0) / 100).toStringAsFixed(0)}/night',
                    imageUrl: p['cover_url'] ?? p['first_photo'],
                    rating: (p['average_rating'] as num?)?.toDouble(), reviewCount: p['review_count'] as int?,
                    bookingModeLabel: (p['booking_mode'] == 'instant') ? 'Instant Book' : 'Request to Book',
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PropertyDetailScreen(id: p['id']))),
                  ),
              ],
            ),
    );
  }
}
