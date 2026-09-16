import 'package:flutter/material.dart';

// Owner inbox: booking requests requiring action + guest threads (Socket.IO live).
class OwnerInboxScreen extends StatelessWidget {
  const OwnerInboxScreen({super.key});
  @override Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: const Text('Inbox')), body: const Center(child: Text('Booking requests requiring action + guest threads.')));
}
