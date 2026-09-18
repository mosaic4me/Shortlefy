import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shortlefy_ui/shortlefy_ui.dart';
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
  String tab = 'upcoming';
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
    Map<String, dynamic> cfg = {};
    try { cfg = Map<String, dynamic>.from(await api.get('/collections/public-config')); } catch (_) {}
    if (!mounted) return;
    final rules = ((d['agreement']?['house_rules'] as List?) ?? []).map((r) => r['label'] ?? r['code'] ?? '').join(', ');
    showDialog(context: context, builder: (ctx) => AlertDialog(
      title: Text(d['title'] ?? ''),
      content: Text('Address: ${d['address_line'] ?? ''}\nCheck-in ${d['agreement']?['check_in_time']} · out ${d['agreement']?['check_out_time']}\nRules: $rules\nEmergency: ${cfg['emergency_contact'] ?? '—'}\nSupport: ${cfg['support_contact'] ?? '—'}'),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
    ));
  }
  Future<void> _cancel(Map<String, dynamic> t) async {
    final go = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Cancel booking?'),
      content: const Text('Refund follows your cancellation policy; no-shows never refund.'),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Cancel booking'))],
    ));
    if (go != true) return;
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    try {
      final r = await api.post("/bookings/${t['id']}/cancel", {});
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Cancelled. Refund due: ${r['refund_due_kobo']} kobo.')));
      _load();
    } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'))); }
  }

  Future<void> _extend(Map<String, dynamic> t) async {
    final ctl = TextEditingController();
    final go = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Extend stay (new linked booking)'),
      content: TextField(controller: ctl, decoration: const InputDecoration(hintText: 'New checkout YYYY-MM-DD')),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Extend'))],
    ));
    if (go != true) return;
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    try {
      await api.post("/bookings/${t['id']}/extend", {'new_check_out_date': ctl.text});
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Extension created — pay to confirm.')));
      _load();
    } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'))); }
  }

  Future<void> _receipt(Map<String, dynamic> t) async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    final r = Map<String, dynamic>.from(await api.get("/bookings/${t['id']}/receipt"));
    if (!mounted) return;
    showDialog(context: context, builder: (ctx) => AlertDialog(
      title: Text('Receipt ${r['booking_code']}'),
      content: Text('${r['property']} · ${r['city']}\n${r['check_in']} → ${r['check_out']} · ${r['nights']} nights\n'
        'Nightly ${formatKobo(r['nightly_rate_kobo'] ?? 0)} · cleaning ${formatKobo(r['cleaning_fee_kobo'] ?? 0)} · service ${formatKobo(r['service_fee_kobo'] ?? 0)}\n'
        'Total ${formatKobo(r['total_amount_kobo'] ?? 0)}\nPayments: ${(r['payments'] as List).length}'),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
    ));
  }

  Future<void> _contactHost(Map<String, dynamic> t) async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    try {
      await api.post('/conversations/for-booking', {'booking_id': t['id']});
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Thread ready — open Inbox to chat.')));
    } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'))); }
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
  List<dynamic> get filtered {
    bool inTab(String s) {
      switch (tab) {
        case 'upcoming': return ['reserved_unpaid', 'pending_payment_confirmation', 'confirmed'].contains(s);
        case 'active': return s == 'checked_in' || s == 'disputed';
        case 'past': return s == 'completed';
        default: return ['cancelled_by_guest', 'cancelled_by_owner', 'expired'].contains(s);
      }
    }
    return trips.where((t) => inTab(t['status'] ?? '')).toList();
  }

  Future<void> _payBalance(Map<String, dynamic> t) async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    try {
      final r = await api.post("/bookings/${t['id']}/pay-balance", {'provider': 'paystack'});
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Balance checkout: ${r['authorization_url'] ?? r['checkout_url'] ?? r['amount_kobo']}')));
    } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'))); }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ShortlefyColors.canvas,
      appBar: AppBar(title: const Text('Trips')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
        children: [
          const SectionHeader(title: 'My Stays'),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [for (final t in ['upcoming', 'active', 'past', 'cancelled'])
            ChoiceChip(label: Text(t), selected: tab == t, onSelected: (_) => setState(() => tab = t))]),
          for (final t in filtered) Card(child: ListTile(
            title: Text(t['booking_code'] ?? ''),
            subtitle: Text('${t['status']} · ${formatKobo(t['total_amount_kobo'] ?? 0)}${t['payment_mode'] == 'deposit' ? ' · deposit ${formatKobo(t['deposit_amount_kobo'] ?? 0)}' : ''}'
              '${(t['status'] == 'reserved_unpaid' && t['reservation_expires_at'] != null) ? '\nHold expires: ${t['reservation_expires_at']}' : ''}'
              '${t['status'] == 'reserved_unpaid' ? (t['owner_decision'] == 'approved' ? '\nOwner approved — complete payment now.' : '\nAwaiting owner approval.') : ''}'),
            trailing: (t['status'] == 'confirmed' || t['status'] == 'checked_in' || (t['status'] as String).startsWith('reserved') || t['status'] == 'pending_payment_confirmation')
                ? Row(mainAxisSize: MainAxisSize.min, children: [
                    TextButton(onPressed: () => _stayDetails(Map<String, dynamic>.from(t)), child: const Text('Stay details')),
                    TextButton(onPressed: () => _contactHost(Map<String, dynamic>.from(t)), child: const Text('Host')),
                    PopupMenuButton<String>(onSelected: (v) {
                      final m = Map<String, dynamic>.from(t);
                      if (v == 'dispute') _openDispute(m);
                      if (v == 'cancel') _cancel(m);
                      if (v == 'extend') _extend(m);
                      if (v == 'receipt') _receipt(m);
                      if (v == 'balance') _payBalance(m);
                    }, itemBuilder: (_) => const [
                      PopupMenuItem(value: 'dispute', child: Text('Open dispute')),
                      PopupMenuItem(value: 'cancel', child: Text('Cancel booking')),
                      PopupMenuItem(value: 'extend', child: Text('Extend stay')),
                      PopupMenuItem(value: 'receipt', child: Text('Receipt')),
                      PopupMenuItem(value: 'balance', child: Text('Pay balance')),
                    ]),
                    if (t['status'] == 'confirmed') TextButton(onPressed: () => _arrive(t['id']), child: const Text("I've arrived")),
                    if (t['status'] == 'checked_in') TextButton(onPressed: () => _review(t['id']), child: const Text('Review')),
                  ])
                : (t['status'] == 'completed'
                    ? Row(mainAxisSize: MainAxisSize.min, children: [
                        TextButton(onPressed: () => _review(t['id']), child: const Text('Review')),
                        TextButton(onPressed: () => _openDispute(Map<String, dynamic>.from(t)), child: const Text('Dispute')),
                      ])
                    : null)))],
      ),
    );
  }
}
