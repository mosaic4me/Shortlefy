import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/providers.dart';
import '../core/api_client.dart';

// Overview (§8.2): today's check-ins/outs, revenue this vs last month,
// pending vs available (live), 30-day occupancy, action inbox.
class OverviewScreen extends ConsumerStatefulWidget {
  const OverviewScreen({super.key});
  @override ConsumerState<OverviewScreen> createState() => _OState();
}
class _OState extends ConsumerState<OverviewScreen> {
  Map<String, dynamic>? balances;
  List<dynamic> analytics = [];
  List<dynamic> reviews = [];
  List<dynamic> pendingStays = [];
  List<dynamic> notes = [];
  final thresholdCtl = TextEditingController(text: '0.4');
  final propCtl = TextEditingController();
  final respCtl = TextEditingController();
  @override void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    try {
      balances = Map<String, dynamic>.from(await api.get('/wallet/balances') as Map);
      analytics = await api.post('/owners/analytics', {'occupancy_threshold': double.tryParse(thresholdCtl.text) ?? 0.4}) as List? ?? [];
      pendingStays = await api.get('/bookings/owner/pending-stays') as List? ?? [];
      try { notes = await api.post('/owners/notes', {}) as List? ?? []; } catch (_) { notes = []; }
    } catch (_) {}
    setState(() {});
  }
  Future<void> _loadReviews() async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    reviews = await api.get('/reviews/property/${propCtl.text}') as List? ?? [];
    setState(() {});
  }

  // Owner check-in path (§4.3): whoever records arrival first starts the 24h clock.
  Future<void> _markArrived(String bookingId) async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    try {
      await api.post('/bookings/$bookingId/check-in', {'method': 'owner_manual'});
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Guest marked arrived — payout clock running.')));
      _load();
    } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'))); }
  }
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Overview')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        Text('Pending: ${formatKobo(balances?['pending_kobo'] ?? 0)}'),
        Text('Available: ${formatKobo(balances?['available_kobo'] ?? 0)}'),
        const SizedBox(height: 8),
        const Text('Revenue · occupancy · market median (30-day, own-data heuristics)'),
        for (final a in analytics) Text('${a['title']}: ${formatKobo(a['revenue_30d_kobo'] ?? 0)} · occ ${(100 * ((a['occupancy_30d'] ?? 0) as num)).toStringAsFixed(0)}%${a['low_occupancy'] == true ? ' LOW' : ''} · median ${a['market_median_kobo'] != null ? formatKobo(a['market_median_kobo']) : '—'}'),
        const SizedBox(height: 8),
        const Text('Verification notes from admin (act, then await re-review)'),
        for (final n in notes) ListTile(title: Text(n['body'] ?? ''), subtitle: Text('${n['target_type']} · ${n['created_at']}')),
        const SizedBox(height: 8),
        const Text('Pending stays (reserved + confirmed, by check-in)'),
        Builder(builder: (_) {
          final today = DateTime.now().toIso8601String().substring(0, 10);
          final tin = pendingStays.where((s) => '${s['check_in_date']}'.startsWith(today)).toList();
          final tout = pendingStays.where((s) => '${s['check_out_date']}'.startsWith(today)).toList();
          return Text("Today: ${tin.length} check-ins · ${tout.length} check-outs");
        }),
        Row(children: [Expanded(child: TextField(controller: thresholdCtl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Low-occupancy threshold (0-1)'))),
          IconButton(icon: const Icon(Icons.refresh), onPressed: _load)]),
        for (final s in pendingStays) ListTile(
          title: Text('${s['booking_code']} · in ${s['check_in_date']}'),
          subtitle: Text('${s['status']}'),
          trailing: (s['status'] == 'confirmed')
              ? TextButton(onPressed: () => _markArrived(s['id']), child: const Text('Mark arrived'))
              : null),
        const SizedBox(height: 8),
        const Text('Reviews — respond to guests'),
        Row(children: [Expanded(child: TextField(controller: propCtl, decoration: const InputDecoration(hintText: 'Property ID'))), IconButton(icon: const Icon(Icons.refresh), onPressed: _loadReviews)]),
        for (final r in reviews) ListTile(title: Text(r['comment'] ?? ''), subtitle: Text('★ ${r['overall_rating']}'),
          trailing: IconButton(icon: const Icon(Icons.reply), onPressed: () async {
            final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
            await api.post("/reviews/${r['id']}/respond", {'response': respCtl.text});
            _loadReviews();
          })),
        TextField(controller: respCtl, decoration: const InputDecoration(hintText: 'Response text')),
      ]),
    );
  }
}
