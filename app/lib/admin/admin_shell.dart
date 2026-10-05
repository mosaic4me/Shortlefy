import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shortlefy_ui/shortlefy_ui.dart';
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
  List<dynamic> config = [];
  Map<String, dynamic>? analytics;
  List<dynamic> users = [];
  List<dynamic> curated = [];
  List<dynamic> audit = [];
  List<dynamic> featured = [];
  List<dynamic> series = [];
  List<dynamic> supportThreads = [];
  List<dynamic> deletions = [];
  List<dynamic> overrides = [];
  final replyCtl = TextEditingController();
  Timer? _poll;

  // Live tabs (bookings monitor, disputes queue) re-pull every 20s while
  // visible — new reservations and dispute filings appear without tab-hopping.
  void _armPoll() {
    _poll?.cancel();
    if (i == 1 || i == 2) {
      _poll = Timer.periodic(const Duration(seconds: 20), (_) { if (mounted) _load(i); });
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    replyCtl.dispose(); reasonCtl.dispose(); resolutionCtl.dispose();
    keyCtl.dispose(); valCtl.dispose(); userQCtl.dispose();
    super.dispose();
  }

  Future<void> _timeseries() async {
    if (series.isNotEmpty) return;
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    try { series = await api.get('/admin/timeseries') as List? ?? []; } catch (_) {}
  }
  final reasonCtl = TextEditingController();
  final resolutionCtl = TextEditingController();
  final keyCtl = TextEditingController();
  final valCtl = TextEditingController();
  final userQCtl = TextEditingController();
  String resolveAction = 'release_owner';

  Future<void> _load(int tab) async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    try {
      if (tab == 0) queue = Map<String, dynamic>.from(await api.get('/admin/verification-queue') as Map);
      if (tab == 1) { final m = Map<String, dynamic>.from(await api.get('/admin/bookings') as Map); bookings = m['bookings'] as List? ?? []; }
      if (tab == 2) disputes = await api.get('/admin/disputes') as List? ?? [];
      if (tab == 2) supportThreads = await api.get('/admin/support-threads') as List? ?? [];
      if (tab == 3) config = await api.get('/admin/config') as List? ?? [];
      if (tab == 3) { try { overrides = await api.get('/admin/commission-overrides') as List? ?? []; } catch (_) { overrides = []; } }
      if (tab == 4) analytics = Map<String, dynamic>.from(await api.get('/admin/analytics') as Map);
      if (tab == 5) users = await api.get('/admin/users?q=${userQCtl.text}') as List? ?? [];
      if (tab == 5) { try { deletions = await api.get('/admin/deletion-requests') as List? ?? []; } catch (_) { deletions = []; } }
      if (tab == 6) curated = await api.get('/collections') as List? ?? [];
      if (tab == 7) { audit = await api.get('/admin/audit-log') as List? ?? []; featured = await api.get('/admin/featured-requests') as List? ?? []; }
    } catch (_) {}
    setState(() {});
  }

  Future<void> _decide(String kind, String id, bool approve) async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    final path = kind == 'owner' ? '/admin/owners/$id/decision' : '/admin/properties/$id/decision';
    await api.post(path, {'approve': approve, 'reason': approve ? null : (reasonCtl.text.isEmpty ? 'Not eligible' : reasonCtl.text)});
    _load(0);
  }

  Future<void> _resolve(String id) async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    await api.post('/admin/disputes/$id/resolve', {'action': resolveAction, 'resolution': resolutionCtl.text});
    _load(2);
  }

  Future<void> _disputeDetail(String id) async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    final d = Map<String, dynamic>.from(await api.get('/admin/disputes/$id'));
    if (!mounted) return;
    final bk = d['booking'] ?? {};
    final convs = (d['conversations'] as List? ?? []);
    showDialog(context: context, builder: (ctx) => AlertDialog(
      title: Text('Dispute ${d['dispute']?['category']}'),
      content: SizedBox(width: 400, child: SingleChildScrollView(child: Text(
        'Booking ${bk['booking_code']} · ${bk['status']} · total ${bk['total_amount_kobo']}\n'
        'Agreement accepted: ${d['acceptance'] != null}\n'
        'Wallet: ${(d['wallet'] as List? ?? []).map((w) => "${w['entry_type']} ${w['amount_kobo']} ${w['status']}").join('; ')}\n'
        'Threads: ${convs.length}'))),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
    ));
  }

  Future<void> _notes(String kind, String id) async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    final notes = await api.get('/admin/verification-notes?target_type=$kind&target_id=$id') as List? ?? [];
    if (!mounted) return;
    showDialog(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Verification notes'),
      content: SizedBox(width: 400, child: SingleChildScrollView(child: Column(children: [
        for (final n in notes) ListTile(title: Text(n['body'] ?? ''), subtitle: Text(n['created_at'] ?? '')),
        TextField(controller: reasonCtl, decoration: const InputDecoration(hintText: 'Request info / note to owner…')),
      ]))),
      actions: [TextButton(onPressed: () async {
        await api.post('/admin/verification-notes', {'target_type': kind, 'target_id': id, 'body': reasonCtl.text});
        reasonCtl.clear();
        if (ctx.mounted) Navigator.pop(ctx);
      }, child: const Text('Send'))],
    ));
  }

  // Proof-of-right documents (§10.1/§19): reject when absent or mismatched.
  Future<void> _propDocs(String id, String title) async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    final docs = await api.get('/admin/properties/$id/documents') as List? ?? [];
    if (!mounted) return;
    showDialog(context: context, builder: (ctx) => AlertDialog(
      title: Text('Proof of right — $title'),
      content: Text(docs.isEmpty ? 'NO DOCUMENTS — reject or request info.' : docs.map((d) => '${d['kind']}: ${d['url']}').join('\n')),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
    ));
  }
  Future<void> _reconcile(String bookingId) async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    try {
      await api.post('/admin/bookings/$bookingId/confirm', {'note': 'Manual confirm from console: ${resolutionCtl.text}'});
      _load(1);
    } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'))); }
  }

  // Queue age in hours for the 48h SLA timer (§10.1).
  String _ageH(dynamic createdAt) {
    try {
      final dt = DateTime.parse('$createdAt');
      return DateTime.now().difference(dt).inHours.toString();
    } catch (_) {
      return '?';
    }
  }

  @override void initState() { super.initState(); _load(0); _armPoll(); }

  @override
  Widget build(BuildContext context) {
    final owners = (queue?['owners'] as List? ?? []);
    final props = (queue?['properties'] as List? ?? []);
    return Scaffold(
      backgroundColor: ShortlefyColors.canvas,
      appBar: AppBar(title: Text('Admin Console', style: ShortlefyType.headline(context, size: 20))),
      body: Row(children: [
        NavigationRail(selectedIndex: i, onDestinationSelected: (v) { setState(() => i = v); _load(v); _armPoll(); },
          destinations: const [
            NavigationRailDestination(icon: Icon(Icons.verified), label: Text('Verify')),
            NavigationRailDestination(icon: Icon(Icons.monitor), label: Text('Bookings')),
            NavigationRailDestination(icon: Icon(Icons.gavel), label: Text('Disputes')),
            NavigationRailDestination(icon: Icon(Icons.settings), label: Text('Config')),
            NavigationRailDestination(icon: Icon(Icons.analytics), label: Text('Stats')),
            NavigationRailDestination(icon: Icon(Icons.people), label: Text('Users')),
            NavigationRailDestination(icon: Icon(Icons.collections), label: Text('Curated')),
            NavigationRailDestination(icon: Icon(Icons.history), label: Text('Audit')),
          ]),
        Expanded(child: Padding(padding: const EdgeInsets.all(20), child: ListView(children: [
          if (i == 0) ...[
            TextField(controller: reasonCtl, decoration: const InputDecoration(hintText: 'Rejection reason (required to reject)')),
            const SectionHeader(title: 'Owners'),
            const SizedBox(height: 8),
            if (owners.isEmpty && props.isEmpty)
              const EmptyState(icon: Icons.verified_outlined, title: 'Queue clear', subtitle: 'No owners or properties awaiting review. SLA holds.'),
            for (final o in owners) Card(child: ListTile(
              title: Text(o['business_name'] ?? o['full_name'] ?? ''),
              subtitle: Text('${_ageH(o['created_at'])}h in queue · banks: ${(o['banks'] as List? ?? []).map((b) => "${b['bank_name']} ${b['resolved_account_name']} ${b['is_verified'] == true ? '✓' : '✗'}").join('; ')}'),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(icon: const Icon(Icons.note_add), onPressed: () => _notes('owner', o['id'])),
                IconButton(icon: const Icon(Icons.check, color: ShortlefyColors.navy), onPressed: () => _decide('owner', o['id'], true)),
                IconButton(icon: const Icon(Icons.close, color: ShortlefyColors.alertTerracotta), onPressed: () => _decide('owner', o['id'], false)),
              ]))),
            const SizedBox(height: 8),
            const SectionHeader(title: 'Properties'),
            const SizedBox(height: 8),
            for (final p in props) Card(child: ListTile(title: Text(p['title'] ?? ''), subtitle: Text('${p['id']}\n${_ageH(p['created_at'])}h in queue'),
              onTap: () => _propDocs(p['id'], p['title'] ?? ''),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(icon: const Icon(Icons.note_add), onPressed: () => _notes('property', p['id'])),
                IconButton(icon: const Icon(Icons.check, color: ShortlefyColors.navy), onPressed: () => _decide('property', p['id'], true)),
                IconButton(icon: const Icon(Icons.close, color: ShortlefyColors.alertTerracotta), onPressed: () => _decide('property', p['id'], false)),
              ]))),
          ],
          if (i == 1) ...[
            const SectionHeader(title: 'Bookings'),
            const SizedBox(height: 8),
            TextField(controller: resolutionCtl, decoration: const InputDecoration(hintText: 'Manual-confirm note (required, audit-logged)')),
            if (bookings.isEmpty)
              const EmptyState(icon: Icons.monitor_outlined, title: 'No bookings in view', subtitle: 'New reservations appear here in real time.'),
            for (final b in bookings) Card(child: ListTile(
              title: Text(b['booking_code'] ?? ''),
              subtitle: Text('${b['created_at'] ?? ''}'),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                StatusPill(status: b['status'] ?? ''),
                if (b['status'] == 'pending_payment_confirmation') IconButton(icon: const Icon(Icons.task_alt), onPressed: () => _reconcile(b['id'])),
              ]))),
          ],
          if (i == 2) ...[
            TextField(controller: resolutionCtl, decoration: const InputDecoration(hintText: 'Resolution note (logged to audit)')),
            DropdownButton<String>(value: resolveAction, items: const [DropdownMenuItem(value: 'release_owner', child: Text('Release to owner')), DropdownMenuItem(value: 'refund_guest_full', child: Text('Refund guest full')), DropdownMenuItem(value: 'refund_guest_partial', child: Text('Refund guest partial')), DropdownMenuItem(value: 'split', child: Text('Split')), DropdownMenuItem(value: 'escalate', child: Text('Escalate'))], onChanged: (v) => setState(() => resolveAction = v!)),
            for (final d in disputes) Card(child: ListTile(
              title: Text(d['category'] ?? ''),
              subtitle: Text('${d['booking_code'] ?? ''}'),
              leading: StatusPill(status: d['status'] ?? ''),
              onTap: () => _disputeDetail(d['id']),
              trailing: IconButton(icon: const Icon(Icons.gavel, color: ShortlefyColors.maroon), onPressed: () => _resolve(d['id'])))),
            if (disputes.isEmpty)
              const EmptyState(icon: Icons.gavel_outlined, title: 'No open disputes', subtitle: 'System-raised no-show reviews land here.'),
            const SectionHeader(title: 'Support threads'),
            const SizedBox(height: 8),
            for (final s in supportThreads) ExpansionTile(title: Text(s['full_name'] ?? 'Guest'),
              children: [
                for (final m in (s['messages'] as List? ?? [])) ListTile(title: Text(m['body'] ?? '')),
                Row(children: [Expanded(child: TextField(controller: replyCtl, decoration: const InputDecoration(hintText: 'Reply as support…'))),
                  IconButton(icon: const Icon(Icons.send), onPressed: () async {
                    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
                    await api.post("/conversations/${s['id']}/messages", {'body': replyCtl.text});
                    replyCtl.clear();
                    _load(2);
                  })]),
              ]),
          ],
          if (i == 3) ...[
            for (final c in config) ListTile(title: Text(c['key'] ?? ''), subtitle: Text('${c['value']}')),
            Row(children: [Expanded(child: TextField(controller: keyCtl, decoration: const InputDecoration(hintText: 'key'))), Expanded(child: TextField(controller: valCtl, decoration: const InputDecoration(hintText: 'value (number)'))),
              IconButton(icon: const Icon(Icons.save), onPressed: () async {
                final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
                await api.post('/admin/config', {'key': keyCtl.text, 'value': num.tryParse(valCtl.text) ?? valCtl.text});
                _load(3);
              })]),
            const Text('Active promotional overrides'),
            for (final o in overrides) ListTile(title: Text('${o['full_name'] ?? ''} — ${o['commission_percentage']}%'), subtitle: Text('${o['reason'] ?? ''} · expires ${o['expires_at'] ?? 'never'}')),
            const Text('Promotional commission override (owner_profile_id + %)'),
            Row(children: [Expanded(child: TextField(controller: userQCtl, decoration: const InputDecoration(hintText: 'owner_profile_id'))),
              IconButton(icon: const Icon(Icons.percent), onPressed: () async {
                final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
                await api.post('/admin/commission-override', {'owner_profile_id': userQCtl.text, 'commission_percentage': num.tryParse(valCtl.text) ?? 0});
                _load(3);
              })]),
          ],
          if (i == 4) ...[
            Text('GMV ${analytics?['gmv_kobo']} · active ${analytics?['active_properties']} · bookings ${analytics?['bookings']} · dispute rate ${analytics?['dispute_rate']}'),
            Text('Take ${analytics?['take_rate'] ?? '—'} · payout reliability ${analytics?['payout_reliability'] ?? '—'} · activation ${analytics?['owner_activation_rate'] ?? '—'} · repeat ${analytics?['repeat_guest_rate'] ?? '—'} · score ${analytics?['avg_review_score'] ?? '—'} · verify ${analytics?['avg_verification_hours'] ?? '—'}h'),
            FutureBuilder(future: _timeseries(), builder: (ctx, snap) => Column(children: [
              for (final d in series) Text('${d['day']}: ${d['bookings']} bookings · GMV ${d['gmv_kobo']}'),
            ])),
          ],
          if (i == 6) ...[
            Row(children: [Expanded(child: TextField(controller: keyCtl, decoration: const InputDecoration(hintText: 'New collection title'))),
              IconButton(icon: const Icon(Icons.add), onPressed: () async {
                final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
                await api.post('/admin/collections', {'title': keyCtl.text});
                keyCtl.clear(); _load(6);
              })]),
            for (final c in curated) ExpansionTile(title: Text(c['title'] ?? ''), children: [
              for (final p in (c['properties'] as List? ?? [])) ListTile(title: Text(p['title'] ?? ''), trailing: IconButton(icon: const Icon(Icons.remove), onPressed: () async {
                final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
                await api.post("/admin/collections/${c['id']}/detach", {'property_id': p['id']});
                _load(6);
              })),
              Row(children: [Expanded(child: TextField(controller: valCtl, decoration: const InputDecoration(hintText: 'Property ID to attach'))),
                IconButton(icon: const Icon(Icons.add), onPressed: () async {
                  final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
                  try { await api.post("/admin/collections/${c['id']}/properties", {'property_id': valCtl.text}); } catch (e) { if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'))); }
                  valCtl.clear(); _load(6);
                })]),
            ]),
          ],
            if (i == 5) ...[
            Row(children: [Expanded(child: TextField(controller: userQCtl, decoration: const InputDecoration(hintText: 'Search name/phone'))), IconButton(icon: const Icon(Icons.search), onPressed: () => _load(5))]),
            for (final u in users) ListTile(title: Text(u['full_name'] ?? ''), subtitle: Text('${u['phone_number']} · ${u['identity_status']}'),
              trailing: IconButton(icon: Icon((u['is_suspended'] == true) ? Icons.lock_open : Icons.lock), onPressed: () async {
                final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
                await api.post("/admin/users/${u['id']}/suspend", {'suspended': u['is_suspended'] != true});
                _load(5);
              })),
            const Text('Deletion requests (NDPA: handle purges IDs, erase deletes post-window)'),
            for (final d in deletions) ListTile(title: Text('${d['full_name']} · ${d['status']}'), subtitle: Text('${d['requested_at']}'),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(icon: const Icon(Icons.cleaning_services), tooltip: 'Handle (purge IDs)',
                  onPressed: () async {
                    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
                    await api.post('/admin/deletion-requests/${d['id']}/handle', {'purge_ids': true});
                    _load(5);
                  }),
                IconButton(icon: const Icon(Icons.delete_forever), tooltip: 'Erase account',
                  onPressed: () async {
                    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
                    try {
                      await api.post('/admin/deletion-requests/${d['id']}/erase', {});
                      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Erased.')));
                    } catch (e) { if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'))); }
                    _load(5);
                  }),
              ])),
          ],
          if (i == 7) ...[
            const Text('Featured requests (approve → attach to collection)'),
            for (final f in featured) ListTile(title: Text('${f['title']}'), subtitle: Text(f['id']),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(icon: const Icon(Icons.check), onPressed: () async {
                  final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
                  final first = (curated.isNotEmpty ? curated.first['id'] : null);
                  if (first == null) return;
                  await api.post("/admin/featured-requests/${f['id']}/decision", {'approve': true, 'collection_id': first});
                  _load(7);
                }),
                IconButton(icon: const Icon(Icons.close), onPressed: () async {
                  final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
                  await api.post("/admin/featured-requests/${f['id']}/decision", {'approve': false});
                  _load(7);
                }),
              ])),
            const Text('Audit log (latest 200)'),
            for (final a in audit.take(200)) ListTile(title: Text(a['action'] ?? ''), subtitle: Text('${a['target_table']} · ${a['created_at']}')),
          ],
        ]))),
      ]),
    );
  }
}
