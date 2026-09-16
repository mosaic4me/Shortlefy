import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/providers.dart';
import '../core/api_client.dart';

// Trips (§7.5): Upcoming/Active/Past/Cancelled. Active stay reveals full address,
// house rules, "I've arrived" (feeds payout clock §4.3). Past stay: soft review nudge.
class TripsScreen extends ConsumerStatefulWidget {
  const TripsScreen({super.key});
  @override ConsumerState<TripsScreen> createState() => _TState();
}

class _TState extends ConsumerState<TripsScreen> {
  List<dynamic> trips = [];
  @override void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    try { trips = await api.get('/bookings/mine/upcoming') as List? ?? []; } catch (_) {}
    setState(() {});
  }
  Future<void> _arrive(String id) async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    await api.post('/bookings/$id/check-in', {'method': 'guest_geofence'});
    _load();
  }
  Future<void> _stayDetails(Map<String, dynamic> t) async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    final d = Map<String, dynamic>.from(await api.get("/properties/${t['property_id']}?for_booking=confirmed"));
    if (!mounted) return;
    final rules = ((d['agreement']?['house_rules'] as List?) ?? []).map((r) => r['label'] ?? r['code'] ?? '').join(', ');
    showDialog(context: context, builder: (ctx) => AlertDialog(
      title: Text(d['title'] ?? ''),
      content: Text('Address: ${d['address_line'] ?? ''}\nCheck-in ${d['agreement']?['check_in_time']} · out ${d['agreement']?['check_out_time']}\nRules: $rules'),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
    ));
  }
  Future<void> _openDispute(Map<String, dynamic> t) async {
    final cat = ['misrepresented', 'safety_issue', 'property_damage', 'no_show_contest', 'other'];
    String sel = cat.first;
    final desc = TextEditingController();
    final go = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Open a dispute (freezes payout)'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        DropdownButton<String>(value: sel, items: [for (final c in cat) DropdownMenuItem(value: c, child: Text(c))], onChanged: (v) => sel = v!),
        TextField(controller: desc, decoration: const InputDecoration(hintText: 'What happened?')),
      ]),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('File'))],
    ));
    if (go != true) return;
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    try {
      await api.post('/disputes', {'booking_id': t['id'], 'category': sel, 'description': desc.text});
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Dispute opened — payout frozen pending review.')));
      _load();
    } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'))); }
  }
  Future<void> _review(String bookingId) async {
    if (!mounted) return;
    final comment = TextEditingController();
    final res = await showDialog<Map<String, dynamic>?>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Leave a review (verified stay)'),
      content: TextField(controller: comment, decoration: const InputDecoration(hintText: 'How was the stay? (1-5 each, default 5)')),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx, {'comment': comment.text}), child: const Text('Submit'))],
    ));
    if (res == null) return;
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    try {
      await api.post('/reviews', {'booking_id': bookingId, 'comment': res['comment']});
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Review submitted.')));
    } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'))); }
  }
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Trips')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [for (final t in trips) Card(child: ListTile(
          title: Text(t['booking_code'] ?? ''), subtitle: Text('${t['status']} · ${formatKobo(t['total_amount_kobo'] ?? 0)}'),
          trailing: (t['status'] == 'confirmed' || t['status'] == 'checked_in')
            ? Row(mainAxisSize: MainAxisSize.min, children: [
                TextButton(onPressed: () => _stayDetails(Map<String, dynamic>.from(t)), child: const Text('Stay details')),
                TextButton(onPressed: () => _openDispute(Map<String, dynamic>.from(t)), child: const Text('Dispute')),
                if (t['status'] == 'confirmed') TextButton(onPressed: () => _arrive(t['id']), child: const Text("I've arrived")),
                if (t['status'] == 'checked_in') TextButton(onPressed: () => _review(t['id']), child: const Text('Review')),
              ])
            : (t['status'] == 'completed' ? TextButton(onPressed: () => _review(t['id']), child: const Text('Review')) : null)))],
      ),
    );
  }
}
