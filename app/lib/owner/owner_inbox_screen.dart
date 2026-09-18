import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/providers.dart';

// Owner inbox: request-to-book approvals (countdown = reservation_expires_at)
// + approve/decline actions, plus guest message threads (same live endpoints
// guests use — owners read and reply here).
class OwnerInboxScreen extends ConsumerStatefulWidget {
  const OwnerInboxScreen({super.key});
  @override ConsumerState<OwnerInboxScreen> createState() => _OState();
}

class _OState extends ConsumerState<OwnerInboxScreen> {
  List<dynamic> requests = [];
  List<dynamic> threads = [];
  List<dynamic> messages = [];
  String? openId;
  final msgCtl = TextEditingController();

  @override void initState() { super.initState(); _load(); _loadThreads(); }

  Future<void> _load() async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    try { requests = await api.get('/bookings/owner/requests') as List? ?? []; } catch (_) { requests = []; }
    setState(() {});
  }

  Future<void> _loadThreads() async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    try { threads = await api.get('/conversations/mine/list') as List? ?? []; } catch (_) { threads = []; }
    setState(() {});
  }

  Future<void> _open(String id) async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    messages = await api.get('/conversations/$id/messages') as List? ?? [];
    try { await api.post('/conversations/$id/read', {}); } catch (_) {}
    setState(() => openId = id);
  }

  Future<void> _send() async {
    if (openId == null || msgCtl.text.isEmpty) return;
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    await api.post('/conversations/$openId/messages', {'body': msgCtl.text});
    msgCtl.clear();
    _open(openId!);
  }

  Future<void> _decide(String id, bool approve) async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    await api.post('/bookings/$id/${approve ? 'approve' : 'decline'}', {});
    _load();
  }

  @override
  Widget build(BuildContext context) {
    if (openId != null) {
      return Scaffold(appBar: AppBar(title: const Text('Thread'), leading: BackButton(onPressed: () => setState(() => openId = null))),
        body: Column(children: [
          Expanded(child: ListView(children: [for (final m in messages) ListTile(title: Text(m['body'] ?? ''))])),
          Row(children: [Expanded(child: TextField(controller: msgCtl)), IconButton(icon: const Icon(Icons.send), onPressed: _send)]),
        ]));
    }
    return Scaffold(appBar: AppBar(title: const Text('Inbox')),
      body: ListView(children: [
        const Padding(padding: EdgeInsets.all(12), child: Text('Requests', style: TextStyle(fontWeight: FontWeight.w700))),
        for (final r in requests) ListTile(
          title: Text('${r['booking_code']} · ${r['guest_count']} guests'),
          subtitle: Text('expires ${r['reservation_expires_at']}'),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(icon: const Icon(Icons.check), onPressed: () => _decide(r['id'], true)),
            IconButton(icon: const Icon(Icons.close), onPressed: () => _decide(r['id'], false)),
          ]),
        ),
        const Padding(padding: EdgeInsets.all(12), child: Text('Guest messages', style: TextStyle(fontWeight: FontWeight.w700))),
        for (final t in threads) ListTile(title: Text(t['last_body'] ?? 'New conversation'), onTap: () => _open(t['id'])),
      ]));
  }
}
