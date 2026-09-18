import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shortlefy_ui/shortlefy_ui.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;
import '../core/providers.dart';

// Guest inbox: conversation list (last message preview) + thread view + send.
// Socket.IO joins the user room for live appends; manual refresh always works.
class InboxScreen extends ConsumerStatefulWidget {
  const InboxScreen({super.key});
  @override ConsumerState<InboxScreen> createState() => _IState();
}
class _IState extends ConsumerState<InboxScreen> {
  List<dynamic> threads = [];
  List<dynamic> messages = [];
  String? openId;
  io.Socket? socket;
  final msgCtl = TextEditingController();
  final supportCtl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadThreads();
    _connect();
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
  void dispose() { socket?.disconnect(); super.dispose(); }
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
  @override
  Widget build(BuildContext context) {
    if (openId == null) {
      return Scaffold(appBar: AppBar(title: const Text('Inbox')), backgroundColor: ShortlefyColors.canvas,
        body: ListView(padding: const EdgeInsets.only(bottom: 110), children: [
          Padding(padding: const EdgeInsets.all(12), child: Row(children: [
            Expanded(child: TextField(controller: supportCtl, decoration: const InputDecoration(hintText: 'Message support…'))),
            IconButton(icon: const Icon(Icons.support_agent), onPressed: () async {
              final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
              final c = await api.post('/conversations/support', {'body': supportCtl.text});
              supportCtl.clear();
              _open(c['id']);
            }),
          ])),
          for (final t in threads) ListTile(title: Text(t['last_body'] ?? 'New conversation'), onTap: () => _open(t['id']))]));
    }
    return Scaffold(appBar: AppBar(title: const Text('Thread'), leading: BackButton(onPressed: () => setState(() => openId = null))),
      body: Column(children: [
        Expanded(child: ListView(children: [for (final m in messages) ListTile(title: Text(m['body'] ?? ''))])),
        Row(children: [Expanded(child: TextField(controller: msgCtl)), IconButton(icon: const Icon(Icons.send), onPressed: _send)]),
      ]));
  }
}
