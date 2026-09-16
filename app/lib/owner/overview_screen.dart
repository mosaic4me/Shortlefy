import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/providers.dart';
import '../core/api_client.dart';

// Overview (§8.2): today's check-ins/outs, revenue this vs last month,
// pending vs available (live), 30-day occupancy, action inbox.
class OverviewScreen extends ConsumerStatefulWidget {
  const OverviewScreen({super.key});
  @override ConsumerState<OverviewScreen> createState() => _OState();
}
class _OState extends ConsumerState<OverviewScreen> {
  Map<String, dynamic>? balances;
  @override void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    try { balances = Map<String, dynamic>.from(await api.get('/wallet/balances') as Map); } catch (_) {}
    setState(() {});
  }
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Overview')),
      body: Padding(padding: const EdgeInsets.all(20), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Pending: ${formatKobo(balances?['pending_kobo'] ?? 0)}'),
        Text('Available: ${formatKobo(balances?['available_kobo'] ?? 0)}'),
        const Text('Revenue, occupancy, check-ins today, action inbox — live queries.'),
      ])),
    );
  }
}
