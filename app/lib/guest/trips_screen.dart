import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shortlefy_ui/shortlefy_ui.dart';
import '../core/providers.dart';
import '../core/api_client.dart';

// Num-safe kobo formatting (PG SUM can arrive as int or double).
String _k(dynamic v) => formatKobo(((v ?? 0) as num).toInt());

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
        'Nightly ${_k(r['nightly_rate_kobo'])} · cleaning ${_k(r['cleaning_fee_kobo'])} · service ${_k(r['service_fee_kobo'])}\n'
        'Total ${_k(r['total_amount_kobo'])}\nPayments: ${(r['payments'] as List).length}'),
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
  Future<void> _review(Map<String, dynamic> t) async {
    if (!mounted) return;
    final comment = TextEditingController();
    final scores = {'cleanliness': 5, 'accuracy': 5, 'communication': 5, 'location': 5, 'value': 5};
    const labels = {'cleanliness': 'Cleanliness', 'accuracy': 'Accuracy', 'communication': 'Communication', 'location': 'Location', 'value': 'Value'};
    final res = await showDialog<Map<String, dynamic>?>(context: context, builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDlg) => AlertDialog(
        title: const Text('Leave a review (verified stay)'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final k in scores.keys)
            Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: Row(children: [
              SizedBox(width: 110, child: Text(labels[k]!, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
              for (var i = 1; i <= 5; i++)
                GestureDetector(
                  onTap: () => setDlg(() => scores[k] = i),
                  child: Icon(i <= scores[k]! ? Icons.star : Icons.star_border,
                      size: 24, color: i <= scores[k]! ? ShortlefyColors.maroon : Colors.grey),
                ),
            ])),
          const SizedBox(height: 8),
          TextField(controller: comment, maxLines: 3, decoration: const InputDecoration(hintText: 'How was the stay?')),
        ])),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx, {'comment': comment.text}), child: const Text('Submit'))],
      ),
    ));
    if (res == null) return;
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    try {
      await api.post('/reviews', {
        'booking_id': t['id'], 'property_id': t['property_id'],
        'cleanliness': scores['cleanliness'], 'accuracy': scores['accuracy'],
        'communication': scores['communication'], 'location_rating': scores['location'],
        'value': scores['value'], 'comment': res['comment'],
      });
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Review submitted — thank you.')));
      _load();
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

  Future<void> _payBalance(Map<String, dynamic> t) async {    var provider = 'paystack';
    final go = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDlg) => AlertDialog(
        title: const Text('Pay balance'),
        content: RadioGroup<String>(
          groupValue: provider,
          onChanged: (v) => setDlg(() => provider = v ?? 'paystack'),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final p in ['paystack', 'monnify'])
              RadioListTile<String>(value: p,
                title: Text(p == 'paystack' ? 'Paystack' : 'Monnify')),
          ]),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Continue'))],
      ),
    ));
    if (go != true) return;
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    try {
      final r = await api.post("/bookings/${t['id']}/pay-balance", {'provider': provider});
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Balance checkout: ${r['authorization_url'] ?? r['checkout_url'] ?? r['amount_kobo']}')));
    } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'))); }
  }

  @override
  Widget build(BuildContext context) {
    final items = filtered;
    return Scaffold(
      backgroundColor: ShortlefyColors.canvas,
      appBar: AppBar(title: Text('Trips', style: ShortlefyType.headline(context, size: 20))),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
          children: [
            const SectionHeader(title: 'My Stays'),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [for (final t in ['upcoming', 'active', 'past', 'cancelled'])
              ChoiceChip(label: Text(t), selected: tab == t, selectedColor: ShortlefyColors.maroon.withValues(alpha: 0.12),
                labelStyle: TextStyle(color: tab == t ? ShortlefyColors.maroon : Colors.grey, fontWeight: FontWeight.w600),
                onSelected: (_) => setState(() => tab = t))]),
            const SizedBox(height: 8),
            if (items.isEmpty)
              EmptyState(
                icon: tab == 'past' ? Icons.card_travel : Icons.luggage,
                title: tab == 'past' ? 'No past stays yet' : 'Nothing here yet',
                subtitle: tab == 'past' ? 'Completed stays land here with receipts and reviews.' : 'When you book a stay it appears here with live status.',
              ),
            for (final t in items) _TripCard(
              t: Map<String, dynamic>.from(t),
              onDetails: () => _stayDetails(Map<String, dynamic>.from(t)),
              onHost: () => _contactHost(Map<String, dynamic>.from(t)),
              onMenu: (v) {
                final m = Map<String, dynamic>.from(t);
                if (v == 'dispute') _openDispute(m);
                if (v == 'cancel') _cancel(m);
                if (v == 'extend') _extend(m);
                if (v == 'receipt') _receipt(m);
                if (v == 'balance') _payBalance(m);
              },
              onArrive: t['status'] == 'confirmed' ? () => _arrive(t['id']) : null,
              onReview: (t['status'] == 'checked_in' || t['status'] == 'completed') ? () => _review(Map<String, dynamic>.from(t)) : null,
              onDispute: t['status'] == 'completed' ? () => _openDispute(Map<String, dynamic>.from(t)) : null,
            ),
          ],
        ),
      ),
    );
  }
}

/// Reference-grade trip card: code + status pill, money lines, hold/approval
/// callouts, quick actions + overflow menu.
class _TripCard extends StatelessWidget {
  final Map<String, dynamic> t;
  final VoidCallback onDetails;
  final VoidCallback onHost;
  final ValueChanged<String> onMenu;
  final VoidCallback? onArrive;
  final VoidCallback? onReview;
  final VoidCallback? onDispute;
  const _TripCard({required this.t, required this.onDetails, required this.onHost, required this.onMenu, this.onArrive, this.onReview, this.onDispute});

  @override
  Widget build(BuildContext context) {
    final status = '${t['status']}';
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(t['booking_code'] ?? '', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: ShortlefyColors.navy))),
          StatusPill(status: status),
        ]),
        const SizedBox(height: 4),
        Text('${_k(t['total_amount_kobo'])}${t['payment_mode'] == 'deposit' ? ' · deposit ${_k(t['deposit_amount_kobo'])}' : ''}',
            style: const TextStyle(fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()])),        if (t['payment_mode'] == 'deposit' && t['balance_due_at'] != null)
          Text('Balance auto-charges before ${t['balance_due_at']} — or pay now from the menu.',
              style: const TextStyle(fontSize: 12, color: Colors.grey)),        if (status == 'reserved_unpaid' && t['reservation_expires_at'] != null)
          Text('Hold expires: ${t['reservation_expires_at']}', style: const TextStyle(fontSize: 12, color: ShortlefyColors.maroon)),
        if (status == 'reserved_unpaid')
          Text(t['owner_decision'] == 'approved' ? 'Owner approved — complete payment now.' : 'Awaiting owner approval.',
              style: const TextStyle(fontSize: 12, color: Colors.grey)),
        const SizedBox(height: 8),
        Wrap(spacing: 4, runSpacing: 4, children: [
          TextButton(onPressed: onDetails, child: const Text('Stay details')),
          TextButton(onPressed: onHost, child: const Text('Host')),
          if (onArrive != null) TextButton(onPressed: onArrive, child: const Text("I've arrived")),
          if (onReview != null) TextButton(onPressed: onReview, child: const Text('Review')),
          if (onDispute != null) TextButton(onPressed: onDispute, child: const Text('Dispute', style: TextStyle(color: ShortlefyColors.maroon))),
          PopupMenuButton<String>(onSelected: onMenu, itemBuilder: (_) => const [
            PopupMenuItem(value: 'dispute', child: Text('Open dispute')),
            PopupMenuItem(value: 'cancel', child: Text('Cancel booking')),
            PopupMenuItem(value: 'extend', child: Text('Extend stay')),
            PopupMenuItem(value: 'receipt', child: Text('Receipt')),
            PopupMenuItem(value: 'balance', child: Text('Pay balance')),
          ]),
        ]),
      ]      ),
    );
  }
}
