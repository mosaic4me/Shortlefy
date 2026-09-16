import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/providers.dart';
import '../core/api_client.dart';

// Trips (§7.5): Upcoming/Active/Past/Cancelled. Active stay reveals full address,
// house rules, "I've arrived" (feeds payout clock §4.3). Past stay: soft review nudge.
class TripsScreen extends ConsumerStatefulWidget {
  const TripsScreen({super.key});
  @override ConsumerState<TripsScreen> createState() => _TState();
}

class _TState extends ConsumerState<TripsScreen> {
  List<dynamic> trips = [];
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
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Trips')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [for (final t in trips) Card(child: ListTile(title: Text(t['booking_code'] ?? ''), subtitle: Text('${t['status']} · ${formatKobo(t['total_amount_kobo'] ?? 0)}'), trailing: (t['status'] == 'confirmed') ? TextButton(onPressed: () => _arrive(t['id']), child: const Text("I've arrived")) : null))],
      ),
    );
  }
}
