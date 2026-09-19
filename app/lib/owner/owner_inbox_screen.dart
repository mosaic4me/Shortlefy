import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shortlefy_ui/shortlefy_ui.dart';
import '../core/providers.dart';

// Owner inbox on the unified standard: request-to-book approvals (countdown =
// reservation_expires_at) + approve/decline, plus guest message threads with
// the same bubble rhythm guests see (mine right/navy, theirs left/white).
class OwnerInboxScreen extends ConsumerStatefulWidget {
  const OwnerInboxScreen({super.key});
  @override ConsumerState<OwnerInboxScreen> createState() => _OState();
}

class _OState extends ConsumerState<OwnerInboxScreen> {
  List<dynamic> requests = [];
  List<dynamic> threads = [];
  List<dynamic> messages = [];
  String? openId;
  String? myId;
  bool loading = true;
  final msgCtl = TextEditingController();

  @override void initState() { super.initState(); _reload(); }

  @override
  void dispose() { msgCtl.dispose(); super.dispose(); }

  Future<void> _reload() async {
    setState(() => loading = true);
    await Future.wait([_load(), _loadThreads(), _whoAmI()]);
    if (mounted) setState(() => loading = false);
  }

  Future<void> _load() async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    try { requests = await api.get('/bookings/owner/requests') as List? ?? []; } catch (_) { requests = []; }
    if (mounted) setState(() {});
  }

  Future<void> _loadThreads() async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    try { threads = await api.get('/conversations/mine/list') as List? ?? []; } catch (_) { threads = []; }
    if (mounted) setState(() {});
  }

  Future<void> _whoAmI() async {
    try {
      final me = await (ref.read(apiProvider)..token = ref.read(sessionProvider)).get('/account/me');
      if (mounted) setState(() => myId = me['id']);
    } catch (_) {}
  }

  Future<void> _open(String id) async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    try {
      messages = await api.get('/conversations/$id/messages') as List? ?? [];
      try { await api.post('/conversations/$id/read', {}); } catch (_) {}
    } catch (_) { messages = []; }
    if (mounted) setState(() => openId = id);
  }

  Future<void> _send() async {
    if (openId == null || msgCtl.text.isEmpty) return;
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    try {
      await api.post('/conversations/$openId/messages', {'body': msgCtl.text});
      msgCtl.clear();
      _open(openId!);
    } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'))); }
  }

  Future<void> _decide(String id, bool approve) async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    try {
      await api.post('/bookings/$id/${approve ? 'approve' : 'decline'}', {});
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(approve ? 'Booking approved.' : 'Request declined.')));
      _load();
    } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'))); }
  }

  @override
  Widget build(BuildContext context) {
    if (openId != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Thread'), leading: BackButton(onPressed: () => setState(() => openId = null))),
        backgroundColor: ShortlefyColors.canvas,
        body: Column(children: [
          Expanded(child: messages.isEmpty
              ? const Center(child: Text('Say hello to start the conversation.', style: TextStyle(color: Colors.grey)))
              : ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 12), children: [
                  for (final m in messages) _OBubble(mine: myId != null && m['sender_id'] == myId, body: '${m['body'] ?? ''}'),
                ])),
          SafeArea(child: Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 12), child: Row(children: [
            Expanded(child: Container(padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(26)),
              child: TextField(controller: msgCtl, decoration: const InputDecoration(hintText: 'Message…', border: InputBorder.none)))),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: _send,
              child: Container(width: 48, height: 48,
                decoration: const BoxDecoration(shape: BoxShape.circle, color: ShortlefyColors.navy),
                child: const Icon(Icons.send_outlined, color: Colors.white, size: 22)),
            ),
          ]))),
        ]));
    }
    return Scaffold(
      appBar: AppBar(title: Text('Inbox', style: ShortlefyType.headline(context, size: 20))),
      backgroundColor: ShortlefyColors.canvas,
      body: RefreshIndicator(
        onRefresh: _reload,
        color: ShortlefyColors.maroon,
        backgroundColor: Colors.white,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 110), children: [
          const SectionHeader(title: 'Requests'),
          const SizedBox(height: 8),
          if (loading) ...[
            const SkeletonBox(height: 76, radius: 16),
            const SizedBox(height: 10),
            const SkeletonBox(height: 76, radius: 16),
            const SizedBox(height: 10),
          ] else if (requests.isEmpty)
            const EmptyState(icon: Icons.request_page_outlined, title: 'No pending requests', subtitle: 'Request-to-book approvals land here with a live expiry countdown.'),
          for (final r in requests)
            Container(margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
              child: ListTile(
                title: Text('${r['booking_code']} · ${r['guest_count']} guests',
                    style: const TextStyle(fontWeight: FontWeight.w700, color: ShortlefyColors.navy)),
                subtitle: Text('expires ${r['reservation_expires_at'] ?? '—'}', style: const TextStyle(fontSize: 12, color: ShortlefyColors.maroon)),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(icon: const Icon(Icons.check, color: ShortlefyColors.navy), onPressed: () => _decide(r['id'], true)),
                  IconButton(icon: const Icon(Icons.close, color: ShortlefyColors.alertTerracotta), onPressed: () => _decide(r['id'], false)),
                ]),
              )),
          const SizedBox(height: 8),
          const SectionHeader(title: 'Guest messages'),
          const SizedBox(height: 8),
          if (!loading && threads.isEmpty)
            const EmptyState(icon: Icons.forum_outlined, title: 'No conversations yet', subtitle: 'Guest messages about your listings appear here.'),
          for (final t in threads)
            Container(margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
              child: ListTile(
                leading: Container(width: 44, height: 44,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: ShortlefyColors.maroon.withValues(alpha: 0.12)),
                  child: const Icon(Icons.person, color: ShortlefyColors.maroon)),
                title: Text(t['last_body'] ?? 'New conversation', maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600, color: ShortlefyColors.navy)),
                trailing: const Icon(Icons.chevron_right, color: Colors.grey),
                onTap: () => _open(t['id']),
              )),
        ]),
      ));
  }
}

/// Owner chat bubble: same rhythm as the guest thread (reference standard).
class _OBubble extends StatelessWidget {
  final bool mine;
  final String body;
  const _OBubble({required this.mine, required this.body});

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.72),
        decoration: BoxDecoration(
          color: mine ? ShortlefyColors.navy : Colors.white,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18), topRight: const Radius.circular(18),
            bottomLeft: Radius.circular(mine ? 18 : 4), bottomRight: Radius.circular(mine ? 4 : 18),
          ),
        ),
        child: Text(body, style: TextStyle(fontSize: 14, color: mine ? Colors.white : ShortlefyColors.navy)),
      ),
    );
  }
}
