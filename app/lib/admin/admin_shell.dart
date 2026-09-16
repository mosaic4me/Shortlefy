import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/providers.dart';

// Admin Console (§10, Flutter web target, same shortlefy_ui): verification queue
// FIRST (gates everything), then bookings monitor, disputes, config, analytics.
class AdminShell extends ConsumerStatefulWidget {
  const AdminShell({super.key});
  @override ConsumerState<AdminShell> createState() => _AState();
}

class _AState extends ConsumerState<AdminShell> {
  int i = 0;
  Map<String, dynamic>? queue;
  List<dynamic> disputes = [];
  Map<String, dynamic>? monitor;

  Future<void> _load(int tab) async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    try {
      if (tab == 0) queue = Map<String, dynamic>.from(await api.get('/admin/verification-queue') as Map);
      if (tab == 1) monitor = Map<String, dynamic>.from(await api.get('/admin/bookings') as Map);
      if (tab == 2) disputes = await api.get('/admin/disputes') as List? ?? [];
    } catch (_) {}
    setState(() {});
  }

  @override void initState() { super.initState(); _load(0); }

  @override
  Widget build(BuildContext context) {
    final titles = ['Verification queue (SLA 48h)', 'Bookings & payments monitor', 'Disputes', 'Config', 'Analytics'];
    return Scaffold(
      appBar: AppBar(title: Text(titles[i])),
      body: Row(children: [
        NavigationRail(
          selectedIndex: i, onDestinationSelected: (v) { setState(() => i = v); _load(v); },
          destinations: const [
            NavigationRailDestination(icon: Icon(Icons.verified), label: Text('Verify')),
            NavigationRailDestination(icon: Icon(Icons.monitor), label: Text('Bookings')),
            NavigationRailDestination(icon: Icon(Icons.gavel), label: Text('Disputes')),
            NavigationRailDestination(icon: Icon(Icons.settings), label: Text('Config')),
            NavigationRailDestination(icon: Icon(Icons.analytics), label: Text('Analytics')),
          ],
        ),
        Expanded(child: Padding(padding: const EdgeInsets.all(20), child: Text(i == 0 ? 'Owners pending: ${(queue?['owners'] as List? ?? []).length}, properties pending: ${(queue?['properties'] as List? ?? []).length}' : i == 1 ? 'Float: ${monitor?['platform_float']}' : 'Disputes open: ${disputes.length}'))),
      ]),
    );
  }
}
