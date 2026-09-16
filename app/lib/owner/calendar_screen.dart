import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/providers.dart';

// Calendar: pick property (id), fetch server-authoritative blocked ranges,
// add personal/maintenance blocks. Booked ranges are auto-derived (never manual).
class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({super.key});
  @override ConsumerState<CalendarScreen> createState() => _CState();
}
class _CState extends ConsumerState<CalendarScreen> {
  final propCtl = TextEditingController();
  List<dynamic> blocked = [];
  final fromCtl = TextEditingController(text: '2026-10-01');
  final toCtl = TextEditingController(text: '2026-11-01');
  Future<void> _load() async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    final r = await api.get('/properties/${propCtl.text}/availability?from=${fromCtl.text}&to=${toCtl.text}');
    setState(() => blocked = (r['blocked'] as List? ?? []));
  }
  Future<void> _block() async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    await api.post('/properties/${propCtl.text}/blocks', {'start_date': fromCtl.text, 'end_date': toCtl.text});
    _load();
  }
  @override
  Widget build(BuildContext context) {
    return Scaffold(appBar: AppBar(title: const Text('Calendar')),
      body: Padding(padding: const EdgeInsets.all(20), child: Column(children: [
        TextField(controller: propCtl, decoration: const InputDecoration(labelText: 'Property ID')),
        Row(children: [Expanded(child: TextField(controller: fromCtl, decoration: const InputDecoration(labelText: 'From'))), Expanded(child: TextField(controller: toCtl, decoration: const InputDecoration(labelText: 'To')))]),
        Row(children: [ElevatedButton(onPressed: _load, child: const Text('Load')), const SizedBox(width: 8), ElevatedButton(onPressed: _block, child: const Text('Block dates'))]),
        for (final b in blocked)
          ListTile(title: Text('${b['s']} → ${b['e']} (${b['kind'] ?? ''})'),
            trailing: (b['kind'] == 'block' && b['id'] != null) ? IconButton(icon: const Icon(Icons.delete), onPressed: () async {
              final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
              await api.post('/properties/blocks/${b['id']}/delete', {});
              _load();
            }) : null),
      ])));
  }
}
