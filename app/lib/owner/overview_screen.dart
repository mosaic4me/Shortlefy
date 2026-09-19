import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shortlefy_ui/shortlefy_ui.dart';
import '../core/providers.dart';
import '../core/api_client.dart';
import '../guest/profile_screen.dart';
import 'onboarding_screen.dart';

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
  // Load state machine: 'ok' | 'signed_out' (401) | 'not_owner' (no owner
  // profile) | 'error' (network/server). Never silent zeros — each state gets
  // its own designed UI with a next action.
  String loadState = 'ok';
  final thresholdCtl = TextEditingController(text: '0.4');
  final propCtl = TextEditingController();
  final respCtl = TextEditingController();
  final disputeCtl = TextEditingController();

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() => loading = true);
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    if (ref.read(sessionProvider) == null) {
      if (mounted) setState(() { loading = false; loadState = 'signed_out'; });
      return;
    }
    try {
      balances = Map<String, dynamic>.from(await api.get('/wallet/balances') as Map);
      analytics = await api.post('/owners/analytics', {'occupancy_threshold': double.tryParse(thresholdCtl.text) ?? 0.4}) as List? ?? [];
      pendingStays = await api.get('/bookings/owner/pending-stays') as List? ?? [];
      try { notes = await api.post('/owners/notes', {}) as List? ?? []; } catch (_) { notes = []; }
      if (mounted) setState(() => loadState = 'ok');
    } on ApiException catch (e) {
      if (mounted) setState(() => loadState = (e.status == 401) ? 'signed_out' : (e.body.contains('not_an_owner') ? 'not_owner' : 'error'));
    } catch (_) {
      if (mounted) setState(() => loadState = 'error');
    }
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

  /// Num-safe kobo formatting: PG SUM() can arrive as int or double — a raw
  /// `as int` cast would crash the hero on real data.
  static String _kobo(dynamic v) => formatKobo(((v ?? 0) as num).toInt());

  /// Designed state card for every non-ok load state — each with a next action.
  Widget _stateCard() {
    switch (loadState) {
      case 'signed_out':
        return Column(children: [
          const EmptyState(icon: Icons.lock_outlined, title: 'Sign in to see your dashboard',
              subtitle: 'Wallet balances, revenue, stays and reviews live here once you sign in.'),
          const SizedBox(height: 12),
          ShortlefyButton(label: 'Sign in', onPressed: () =>
              Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfileScreen()))),
        ]);
      case 'not_owner':
        return Column(children: [
          const EmptyState(icon: Icons.storefront_outlined, title: 'No host profile yet',
              subtitle: 'This account has no owner profile. Complete the 4-step host application to unlock your dashboard.'),
          const SizedBox(height: 12),
          ShortlefyButton(label: 'Become a Host', onPressed: () =>
              Navigator.push(context, MaterialPageRoute(builder: (_) => const OnboardingScreen()))),
        ]);
      default:
        return Column(children: [
          const EmptyState(icon: Icons.cloud_off_outlined, title: 'Couldn’t load your dashboard',
              subtitle: 'Check your connection and retry.'),
          const SizedBox(height: 12),
          ShortlefyButton(label: 'Retry', onPressed: _load),
        ]);
    }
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
          : loadState != 'ok'
              ? ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 110), children: [_stateCard()])
              : ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 110), children: [
              // Balance hero.
              Container(padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(color: ShortlefyColors.navy, borderRadius: BorderRadius.circular(22)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Wallet', style: TextStyle(color: Colors.white70, fontSize: 13)),
                  Text(_kobo(balances?['available_kobo']),
                      style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800, fontFeatures: [FontFeature.tabularFigures()])),
                  Text('Available · ${_kobo(balances?['pending_kobo'])} pending · ${_kobo(balances?['held_kobo'])} held',
                      style: const TextStyle(color: Colors.white70, fontSize: 12)),
                  Text('Today: $tin check-ins · $tout check-outs', style: const TextStyle(color: ShortlefyColors.champagneGold, fontSize: 12, fontWeight: FontWeight.w600)),
                ])),
              const SizedBox(height: 18),
              const SectionHeader(title: 'Revenue · 30 days'),
              const SizedBox(height: 8),
              Row(children: [Expanded(child: TextField(controller: thresholdCtl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Low-occupancy threshold'))),
                IconButton(icon: const Icon(Icons.refresh), onPressed: _load)]),
              if (analytics.isEmpty)
                const Padding(padding: EdgeInsets.symmetric(vertical: 6),
                  child: Text('No revenue yet — publish a listing and revenue per property appears here.', style: TextStyle(color: Colors.grey, fontSize: 13))),
              for (final a in analytics)
                Card(child: ListTile(
                  title: Text(a['title'] ?? ''),
                  subtitle: Text('${_kobo(a['revenue_30d_kobo'])} · occ ${(100 * ((a['occupancy_30d'] ?? 0) as num)).toStringAsFixed(0)}% · median ${a['market_median_kobo'] != null ? _kobo(a['market_median_kobo']) : '—'}'),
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
              if (pendingStays.isEmpty)
                const Padding(padding: EdgeInsets.symmetric(vertical: 6),
                  child: Text('No upcoming stays — confirmed bookings land here for check-in.', style: TextStyle(color: Colors.grey, fontSize: 13))),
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
