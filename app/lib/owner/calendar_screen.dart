import 'package:flutter/material.dart';

// Calendar: unified multi-property view; availability derived live from bookings
// (never manual for booked dates) + availability_blocks for personal/maintenance.
class CalendarScreen extends StatelessWidget {
  const CalendarScreen({super.key});
  @override Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: const Text('Calendar')), body: const Center(child: Text('Unified calendar — block/unblock via /properties/:id/blocks; booked ranges auto-derived.')));
}

class OwnerInboxPlaceholder extends StatelessWidget {
  const OwnerInboxPlaceholder({super.key});
  @override Widget build(BuildContext context) => const SizedBox();
}
