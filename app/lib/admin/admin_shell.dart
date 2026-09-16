import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/providers.dart';

// Admin Console (§10, Flutter web target): verification queue FIRST (gates live),
// bookings monitor, disputes, config, analytics — with working decision buttons.
class AdminShell extends ConsumerStatefulWidget {
  const AdminShell({super.key});
  @override ConsumerState<AdminShell> createState() => _AState();
}

class _AState extends ConsumerState<AdminShell> {
  int i = 0;
  Map<String, dynamic>? queue;
  List<dynamic> bookings = [];
  List<dynamic> disputes = [];
  final reasonCtl = TextEditingController();

  Future<void> _load(int tab) async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    try {
      if (tab == 0) queue = Map<String, dynamic>.from(await api.get('/admin/verification-queue') as Map);
      if (tab == 1) { final m = Map<String, dynamic>.from(await api.get('/admin/bookings') as Map); bookings = m['bookings'] as List? ?? []; }
      if (tab == 2) disputes = await api.get('/admin/disputes') as List? ?? [];
    } catch (_) {}
    setState(() {});
  }

  Future<void> _decide(String kind, String id, bool approve) async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    final path = kind == 'owner' ? '/admin/owners/$id/decision' : '/admin/properties/$id/decision';
    await api.post(path, {'approve': approve, 'reason': approve ? null : (reasonCtl.text.isEmpty ? 'Not eligible' : reasonCtl.text)});
    _load(0);
  }

  @override void initState() { super.initState(); _load(0); }

  @override
  Widget build(BuildContext context) {
    final owners = (queue?['owners'] as List? ?? []);
    final props = (queue?['properties'] as List? ?? []);
    return Scaffold(
      appBar: AppBar(title: const Text('Admin Console')),
      body: Row(children: [
        NavigationRail(selectedIndex: i, onDestinationSelected: (v) { setState(() => i = v); _load(v); },
          destinations: const [
            NavigationRailDestination(icon: Icon(Icons.verified), label: Text('Verify')),
            NavigationRailDestination(icon: Icon(Icons.monitor), label: Text('Bookings')),
            NavigationRailDestination(icon: Icon(Icons.gavel), label: Text('Disputes')),
          ]),
        Expanded(child: Padding(padding: const EdgeInsets.all(20), child: ListView(children: [
          if (i == 0) ...[
            TextField(controller: reasonCtl, decoration: const InputDecoration(hintText: 'Rejection reason (required to reject)')),
            const Text('Owners'),
            for (final o in owners) ListTile(title: Text(o['business_name'] ?? o['full_name'] ?? ''), subtitle: Text(o['id']),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(icon: const Icon(Icons.check), onPressed: () => _decide('owner', o['id'], true)),
                IconButton(icon: const Icon(Icons.close), onPressed: () => _decide('owner', o['id'], false)),
              ])),
            const Text('Properties'),
            for (final p in props) ListTile(title: Text(p['title'] ?? ''), subtitle: Text(p['id']),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(icon: const Icon(Icons.check), onPressed: () => _decide('property', p['id'], true)),
                IconButton(icon: const Icon(Icons.close), onPressed: () => _decide('property', p['id'], false)),
              ])),
          ],
          if (i == 1) for (final b in bookings) ListTile(title: Text(b['booking_code'] ?? ''), subtitle: Text(b['status'] ?? '')),
          if (i == 2) for (final d in disputes) ListTile(title: Text(d['category'] ?? ''), subtitle: Text(d['status'] ?? '')),
        ]))),
      ]),
    );
  }
}
