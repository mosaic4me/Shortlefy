import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/providers.dart';

// Guest inbox: threads from /conversations (Socket.IO live updates).
class InboxScreen extends ConsumerStatefulWidget {
  const InboxScreen({super.key});
  @override ConsumerState<InboxScreen> createState() => _IState();
}
class _IState extends ConsumerState<InboxScreen> {
  @override Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: const Text('Inbox')), body: const Center(child: Text('Guest↔owner + support threads (Socket.IO live).')));
}
