import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shortlefy_ui/shortlefy_ui.dart';
import '../core/providers.dart';
import '../core/api_client.dart';

// Overview (§8.2) on the unified standard: navy balance hero, sectioned white
// cards (revenue, notes, stays, reviews), skeleton while loading, owner dispute
// + mark-arrived actions inline.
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
  bool loading = true;
  final thresholdCtl = TextEditingController(text: '0.4');
  final propCtl = TextEditingController();
  final respCtl = TextEditingController();
  final disputeCtl = TextEditingController();

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() => loading = true);
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    try {
      balances = Map<String, dynamic>.from(await api.get('/wallet/balances') as Map);
      analytics = await api.post('/owners/analytics', {'occupancy_threshold': double.tryParse(thresholdCtl.text) ?? 0.4}) as List? ?? [];
      pendingStays = await api.get('/bookings/owner/pending-stays') as List? ?? [];
      try { notes = await api.post('/owners/notes', {}) as List? ?? []; } catch (_) { notes = []; }
    } catch (_) {}
    if (mounted) setState(() => loading = false);
  }

  Future<void> _loadReviews() async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    try { reviews = await api.get('/reviews/property/${propCtl.text}') as List? ?? []; } catch (_) { reviews = []; }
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

  Future<void> _openDispute(String bookingId) async {
    const cats = ['property_damage', 'no_show_contest', 'other'];
    var sel = cats.first;
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Open dispute (freezes payout)'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        DropdownButton<String>(value: sel, items: [for (final c in cats) DropdownMenuItem(value: c, child: Text(c))], onChanged: (v) { if (v != null) sel = v; }),
        TextField(controller: disputeCtl, decoration: const InputDecoration(hintText: 'Damage / incident details')),
      ]),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('File'))],
    ));
    if (ok != true) return;
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    try {
      await api.post('/disputes', {'booking_id': bookingId, 'category': sel, 'description': disputeCtl.text});
      disputeCtl.clear();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Dispute opened — payout frozen pending review.')));
    } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'))); }
  }

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now().toIso8601String().substring(0, 10);
    final tin = pendingStays.where((s) => '${s['check_in_date']}'.startsWith(today)).length;
    final tout = pendingStays.where((s) => '${s['check_out_date']}'.startsWith(today)).length;
    return Scaffold(
      backgroundColor: ShortlefyColors.canvas,
      appBar: AppBar(title: Text('Overview', style: ShortlefyType.headline(context, size: 20))),
      body: loading
          ? ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 110), children: const [
              SkeletonBox(height: 120, radius: 22),
              SizedBox(height: 12),
              SkeletonBox(height: 90, radius: 18),
              SizedBox(height: 12),
              SkeletonBox(height: 90, radius: 18),
            ])
          : ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 110), children: [
              // Balance hero.
              Container(padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(color: ShortlefyColors.navy, borderRadius: BorderRadius.circular(22)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Wallet', style: TextStyle(color: Colors.white70, fontSize: 13)),
                  Text(formatKobo(balances?['available_kobo'] ?? 0),
                      style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800, fontFeatures: [FontFeature.tabularFigures()])),
                  Text('Available · ${formatKobo(balances?['pending_kobo'] ?? 0)} pending · ${formatKobo(balances?['held_kobo'] ?? 0)} held',
                      style: const TextStyle(color: Colors.white70, fontSize: 12)),
                  Text('Today: $tin check-ins · $tout check-outs', style: const TextStyle(color: ShortlefyColors.champagneGold, fontSize: 12, fontWeight: FontWeight.w600)),
                ])),
              const SizedBox(height: 18),
              const SectionHeader(title: 'Revenue · 30 days'),
              const SizedBox(height: 8),
              Row(children: [Expanded(child: TextField(controller: thresholdCtl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Low-occupancy threshold'))),
                IconButton(icon: const Icon(Icons.refresh), onPressed: _load)]),
              for (final a in analytics)
                Card(child: ListTile(
                  title: Text(a['title'] ?? ''),
                  subtitle: Text('${formatKobo(a['revenue_30d_kobo'] ?? 0)} · occ ${(100 * ((a['occupancy_30d'] ?? 0) as num)).toStringAsFixed(0)}% · median ${a['market_median_kobo'] != null ? formatKobo(a['market_median_kobo']) : '—'}'),
                  trailing: a['low_occupancy'] == true
                      ? const Chip(label: Text('LOW', style: TextStyle(color: ShortlefyColors.maroon)), backgroundColor: Colors.white, side: BorderSide(color: ShortlefyColors.maroon))
                      : null,
                )),
              const SizedBox(height: 14),
              const SectionHeader(title: 'Verification notes'),
              const SizedBox(height: 8),
              if (notes.isEmpty) const Text('No notes from admin. Your listings are clear.', style: TextStyle(color: Colors.grey)),
              for (final n in notes) Card(child: ListTile(title: Text(n['body'] ?? ''), subtitle: Text('${n['target_type']} · ${n['created_at']}'))),
              const SizedBox(height: 14),
              const SectionHeader(title: 'Pending stays'),
              const SizedBox(height: 8),
              for (final s in pendingStays) Card(child: ListTile(
                title: Text('${s['booking_code']} · in ${s['check_in_date']}'),
                subtitle: Text('${s['status']}'),
                trailing: (s['status'] == 'confirmed')
                    ? Row(mainAxisSize: MainAxisSize.min, children: [
                        TextButton(onPressed: () => _markArrived(s['id']), child: const Text('Mark arrived')),
                        TextButton(onPressed: () => _openDispute(s['id']), child: const Text('Dispute', style: TextStyle(color: ShortlefyColors.maroon))),
                      ])
                    : TextButton(onPressed: () => _openDispute(s['id']), child: const Text('Dispute', style: TextStyle(color: ShortlefyColors.maroon))),
              )),
              const SizedBox(height: 14),
              const SectionHeader(title: 'Guest reviews'),
              const SizedBox(height: 8),
              Row(children: [Expanded(child: TextField(controller: propCtl, decoration: const InputDecoration(hintText: 'Property ID'))), IconButton(icon: const Icon(Icons.refresh), onPressed: _loadReviews)]),
              for (final r in reviews) Card(child: ListTile(
                title: Text(r['comment'] ?? ''),
                subtitle: Text('★ ${r['overall_rating']}'),
                trailing: IconButton(icon: const Icon(Icons.reply), onPressed: () async {
                  final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
                  await api.post("/reviews/${r['id']}/respond", {'response': respCtl.text});
                  _loadReviews();
                }),
              )),
              TextField(controller: respCtl, decoration: const InputDecoration(hintText: 'Response text')),
            ]),
    );
  }
}
