import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shortlefy_ui/shortlefy_ui.dart';
import '../core/providers.dart';
import 'property_detail_screen.dart';

// Wishlist: server-side boards (migration 003). Create board, add current
// property from Detail via board picker (Detail passes property id).
class WishlistScreen extends ConsumerStatefulWidget {
  const WishlistScreen({super.key});
  @override ConsumerState<WishlistScreen> createState() => _WState();
}
class _WState extends ConsumerState<WishlistScreen> {
  List<dynamic> boards = [];
  final titleCtl = TextEditingController();
  @override void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    try { boards = await api.get('/wishlist/boards') as List? ?? []; } catch (_) { boards = []; }
    setState(() {});
  }
  @override
  Widget build(BuildContext context) {
    return Scaffold(appBar: AppBar(title: const Text('Wishlist')), backgroundColor: ShortlefyColors.canvas,
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 110), children: [
        const SectionHeader(title: 'Saved Stays'),
        const SizedBox(height: 8),
        Row(children: [Expanded(child: TextField(controller: titleCtl, decoration: const InputDecoration(hintText: 'New board name'))),
          IconButton(icon: const Icon(Icons.add), onPressed: () async {
            final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
            await api.post('/wishlist/boards', {'title': titleCtl.text});
            titleCtl.clear(); _load();
          })]),
        for (final b in boards)
          ExpansionTile(title: Text(b['title'] ?? ''), trailing: IconButton(icon: const Icon(Icons.delete), onPressed: () async {
            final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
            await api.post("/wishlist/boards/${b['id']}/delete", {});
            _load();
          }), children: [for (final it in (b['items'] as List? ?? [])) ListTile(title: Text(it['title'] ?? ''), subtitle: Text(it['neighborhood'] ?? ''),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PropertyDetailScreen(id: it['id']))),
            trailing: IconButton(icon: const Icon(Icons.remove), onPressed: () async {
              final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
              await api.post("/wishlist/boards/${b['id']}/remove", {'property_id': it['id']});
              _load();
            }))]),
      ]));
  }
}
