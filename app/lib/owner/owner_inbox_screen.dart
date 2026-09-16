import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/providers.dart';

// Owner inbox: request-to-book approvals (countdown = reservation_expires_at)
// + approve/decline actions hitting real endpoints.
class OwnerInboxScreen extends ConsumerStatefulWidget {
  const OwnerInboxScreen({super.key});
  @override ConsumerState<OwnerInboxScreen> createState() => _OState();
}
class _OState extends ConsumerState<OwnerInboxScreen> {
  List<dynamic> requests = [];
  @override void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    try { requests = await api.get('/bookings/owner/requests') as List? ?? []; } catch (_) { requests = []; }
    setState(() {});
  }
  Future<void> _decide(String id, bool approve) async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    await api.post('/bookings/$id/${approve ? 'approve' : 'decline'}', {});
    _load();
  }
  @override
  Widget build(BuildContext context) {
    return Scaffold(appBar: AppBar(title: const Text('Requests')),
      body: ListView(children: [for (final r in requests) ListTile(
        title: Text('${r['booking_code']} · ${r['guest_count']} guests'),
        subtitle: Text('expires ${r['reservation_expires_at']}'),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          IconButton(icon: const Icon(Icons.check), onPressed: () => _decide(r['id'], true)),
          IconButton(icon: const Icon(Icons.close), onPressed: () => _decide(r['id'], false)),
        ]),
      )]));
  }
}
