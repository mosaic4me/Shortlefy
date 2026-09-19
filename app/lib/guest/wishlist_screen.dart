import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shortlefy_ui/shortlefy_ui.dart';
import '../core/providers.dart';
import 'property_detail_screen.dart';

// Wishlist on the unified standard: board composer card, board cards with item
// thumbnails, tap-through to detail, skeleton first paint, designed empty state.
class WishlistScreen extends ConsumerStatefulWidget {
  const WishlistScreen({super.key});
  @override ConsumerState<WishlistScreen> createState() => _WState();
}

class _WState extends ConsumerState<WishlistScreen> {
  List<dynamic> boards = [];
  bool loading = true;
  final titleCtl = TextEditingController();

  @override void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    try { boards = await api.get('/wishlist/boards') as List? ?? []; } catch (_) { boards = []; }
    if (mounted) setState(() => loading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Wishlist', style: ShortlefyType.headline(context, size: 20))),
      backgroundColor: ShortlefyColors.canvas,
      body: RefreshIndicator(
        onRefresh: () async { setState(() => loading = true); await _load(); },
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 110), children: [
          const SectionHeader(title: 'Saved Stays'),
          const SizedBox(height: 8),
          Container(padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
            child: Row(children: [
              Expanded(child: TextField(controller: titleCtl, decoration: const InputDecoration(hintText: 'New board name', border: InputBorder.none, contentPadding: EdgeInsets.symmetric(horizontal: 12)))),
              GestureDetector(
                onTap: () async {
                  if (titleCtl.text.isEmpty) return;
                  final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
                  await api.post('/wishlist/boards', {'title': titleCtl.text});
                  titleCtl.clear();
                  _load();
                },
                child: Container(width: 44, height: 44,
                  decoration: const BoxDecoration(shape: BoxShape.circle, color: ShortlefyColors.navy),
                  child: const Icon(Icons.add, color: Colors.white)),
              ),
            ])),
          const SizedBox(height: 8),
          if (loading)
            const Column(children: [SkeletonBox(height: 90, radius: 18), SizedBox(height: 10), SkeletonBox(height: 90, radius: 18)]),
          if (!loading && boards.isEmpty)
            const EmptyState(icon: Icons.favorite_border, title: 'No saved stays yet', subtitle: 'Tap the heart on any property to build boards for trips.'),
          for (final b in boards)
            Container(margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
              child: ExpansionTile(
                title: Text(b['title'] ?? '', style: const TextStyle(fontWeight: FontWeight.w700, color: ShortlefyColors.navy)),
                subtitle: Text('${(b['items'] as List? ?? []).length} stays'),
                trailing: IconButton(icon: const Icon(Icons.delete_outline, color: Colors.grey), onPressed: () async {
                  final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
                  await api.post("/wishlist/boards/${b['id']}/delete", {});
                  _load();
                }),
                children: [for (final it in (b['items'] as List? ?? [])) ListTile(
                  leading: (it['photo'] ?? '') != ''
                      ? ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.network(it['photo'], width: 52, height: 52, fit: BoxFit.cover))
                      : Container(width: 52, height: 52,
                          decoration: BoxDecoration(color: ShortlefyColors.mist, borderRadius: BorderRadius.circular(10)),
                          child: const Icon(Icons.photo, color: Colors.grey)),
                  title: Text(it['title'] ?? ''),
                  subtitle: Text(it['neighborhood'] ?? ''),
                  trailing: IconButton(icon: const Icon(Icons.remove_circle_outline, color: Colors.grey), onPressed: () async {
                    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
                    await api.post("/wishlist/boards/${b['id']}/remove", {'property_id': it['id']});
                    _load();
                  }),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PropertyDetailScreen(id: it['id']))),
                )],
              )),
        ]),
      ));
  }
}
