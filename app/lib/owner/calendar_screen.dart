import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shortlefy_ui/shortlefy_ui.dart';
import '../core/providers.dart';

// Calendar on the unified standard: property picker (or portfolio ALL feed),
// server-authoritative blocked ranges, manual block/unblock, iCal import/export.
// Booked ranges are auto-derived (never manual, §8.4).
class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({super.key});
  @override ConsumerState<CalendarScreen> createState() => _CState();
}

class _CState extends ConsumerState<CalendarScreen> {
  String? propId;
  List<dynamic> myProps = [];
  List<dynamic> blocked = [];
  final fromCtl = TextEditingController(text: '2026-10-01');
  final toCtl = TextEditingController(text: '2026-11-01');
  final icsCtl = TextEditingController();

  @override
  void initState() { super.initState(); _loadProps(); }

  Future<void> _loadProps() async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    try { myProps = await api.post('/owners/properties', {}) as List? ?? []; } catch (_) { myProps = []; }
    setState(() {});
  }

  bool get _all => propId == null || propId == 'ALL';

  String? loadError;

  Future<void> _load() async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    try {
      if (_all) {
      final r = await api.get('/bookings/owner/calendar?from=${fromCtl.text}&to=${toCtl.text}');
      if (!mounted) return;
      setState(() {
        blocked = [...(r['bookings'] as List? ?? []).map((b) => {'s': b['check_in_date'], 'e': b['check_out_date'], 'kind': 'booking:${b['status']}', 'title': b['title']}), ...(r['blocks'] as List? ?? []).map((b) => {'s': b['start_date'], 'e': b['end_date'], 'kind': 'block', 'id': b['id'], 'title': b['title']})];
        loadError = null;
      });
      return;
    }
    final r = await api.get('/properties/$propId/availability?from=${fromCtl.text}&to=${toCtl.text}');
      if (!mounted) return;
      setState(() {
        blocked = (r['blocked'] as List? ?? []);
        loadError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => loadError = 'Couldn’t load calendar. Check connection and retry.');
    }
  }

  Future<void> _block() async {
    if (_all) return;
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    await api.post('/properties/$propId/blocks', {'start_date': fromCtl.text, 'end_date': toCtl.text});
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ShortlefyColors.canvas,
      appBar: AppBar(title: Text('Calendar', style: ShortlefyType.headline(context, size: 20))),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 110), children: [
        DropdownButton<String>(
          value: propId,
          hint: const Text('Property (or portfolio)'),
          items: [const DropdownMenuItem(value: 'ALL', child: Text('ALL properties')), for (final p in myProps) DropdownMenuItem(value: p['id'] as String, child: Text(p['title'] ?? ''))],
          onChanged: (v) => setState(() => propId = v),
        ),
        Row(children: [Expanded(child: TextField(controller: fromCtl, decoration: const InputDecoration(labelText: 'From'))), Expanded(child: TextField(controller: toCtl, decoration: const InputDecoration(labelText: 'To')))]),
        Row(children: [ShortlefyButton(label: 'Load', onPressed: _load, primary: false), const SizedBox(width: 8), ShortlefyButton(label: 'Block dates', onPressed: _all ? null : _block)]),
        if (!_all && propId != null)
          SelectableText('iCal feed: ${(ref.read(apiProvider)).baseUrl}/properties/$propId/calendar.ics',
            style: const TextStyle(fontSize: 12, color: Colors.grey)),
        if (!_all) ...[
          Row(children: [Expanded(child: TextField(controller: icsCtl, decoration: const InputDecoration(hintText: 'Paste external iCal feed to import blocks'))),
            IconButton(icon: const Icon(Icons.download), onPressed: () async {
              final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
              try {
                final r = await api.post('/properties/$propId/calendar-import', {'ics': icsCtl.text});
                if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Imported ${r['imported']} ranges.')));
                _load();
              } catch (e) { if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'))); }
            })]),
        ],
        const SizedBox(height: 8),
        if (loadError != null)
          Container(padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
            child: Text(loadError!, style: const TextStyle(color: ShortlefyColors.maroon))),
        for (final b in blocked)
          Card(child: ListTile(title: Text('${b['s']} → ${b['e']} (${b['kind'] ?? ''})${b['title'] != null ? ' · ${b['title']}' : ''}'),
            trailing: (b['kind'] == 'block' && b['id'] != null) ? IconButton(icon: const Icon(Icons.delete), onPressed: () async {
              final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
              await api.post('/properties/blocks/${b['id']}/delete', {});
              _load();
            }) : null)),
      ]));
  }
}
