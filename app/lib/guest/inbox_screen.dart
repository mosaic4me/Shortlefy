import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shortlefy_ui/shortlefy_ui.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;
import '../core/providers.dart';

// Guest inbox on the unified standard: thread cards with last-message preview,
// support composer, and a real chat thread (mine right/navy, theirs left/white)
// with socket live-append, read receipts, pull refresh and empty states.
class InboxScreen extends ConsumerStatefulWidget {
  const InboxScreen({super.key});
  @override ConsumerState<InboxScreen> createState() => _IState();
}

class _IState extends ConsumerState<InboxScreen> {
  List<dynamic> threads = [];
  List<dynamic> messages = [];
  String? openId;
  String? myId;
  io.Socket? socket;
  final msgCtl = TextEditingController();
  final supportCtl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadThreads();
    _whoAmI();
    _connect();
  }

  Future<void> _whoAmI() async {
    try {
      final me = await (ref.read(apiProvider)..token = ref.read(sessionProvider)).get('/account/me');
      if (mounted) setState(() => myId = me['id']);
    } catch (_) {}
  }

  void _connect() {
    try {
      final api = ref.read(apiProvider);
      socket = io.io(api.baseUrl, io.OptionBuilder().setTransports(['websocket']).disableAutoConnect().build());
      socket!.connect();
      socket!.on('new_message', (_) {
        if (openId != null) {
          _open(openId!);
        } else {
          _loadThreads();
        }
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    socket?.disconnect();
    msgCtl.dispose();
    supportCtl.dispose();
    super.dispose();
  }

  Future<void> _loadThreads() async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    try { threads = await api.get('/conversations/mine/list') as List? ?? []; } catch (_) { threads = []; }
    if (mounted) setState(() {});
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
    } catch (_) {}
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
                  for (final m in messages) _Bubble(mine: myId != null && m['sender_id'] == myId, body: '${m['body'] ?? ''}'),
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
        onRefresh: _loadThreads,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 110), children: [
          const SectionHeader(title: 'Messages'),
          const SizedBox(height: 8),
          Container(padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
            child: Row(children: [
              Expanded(child: TextField(controller: supportCtl, decoration: const InputDecoration(hintText: 'Message support…', border: InputBorder.none, contentPadding: EdgeInsets.symmetric(horizontal: 12)))),
              GestureDetector(
                onTap: () async {
                  if (supportCtl.text.isEmpty) return;
                  final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
                  try {
                    final c = await api.post('/conversations/support', {'body': supportCtl.text});
                    supportCtl.clear();
                    _open(c['id']);
                  } catch (_) {}
                },
                child: Container(width: 44, height: 44,
                  decoration: const BoxDecoration(shape: BoxShape.circle, color: ShortlefyColors.navy),
                  child: const Icon(Icons.support_agent, color: Colors.white, size: 22)),
              ),
            ])),
          const SizedBox(height: 8),
          if (threads.isEmpty)
            const EmptyState(icon: Icons.forum_outlined, title: 'No conversations yet', subtitle: 'Message a host from any stay, or contact support above.'),
          for (final t in threads)
            Container(margin: const EdgeInsets.only(bottom: 10), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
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

/// Chat bubble: mine right/navy, theirs left/white (reference rhythm).
class _Bubble extends StatelessWidget {
  final bool mine;
  final String body;
  const _Bubble({required this.mine, required this.body});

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
