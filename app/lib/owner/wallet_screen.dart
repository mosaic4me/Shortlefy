import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shortlefy_ui/shortlefy_ui.dart';
import '../core/providers.dart';
import '../core/api_client.dart';

// Wallet (§8.7): pending vs available always visible; full ledger; withdraw flow
// (amount -> verified bank -> PIN/biometric -> idempotent transfer, tracked).
class WalletScreen extends ConsumerStatefulWidget {
  const WalletScreen({super.key});
  @override ConsumerState<WalletScreen> createState() => _WState();
}
class _WState extends ConsumerState<WalletScreen> {
  Map<String, dynamic>? b;
  List<dynamic> ledger = [];
  List<dynamic> withdrawals = [];
  List<dynamic> forecast = [];
  final pinCtl = TextEditingController();
  @override void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    try {
      b = Map<String, dynamic>.from(await api.get('/wallet/balances') as Map);
      ledger = await api.get('/wallet/ledger') as List? ?? [];
      withdrawals = await api.get('/wallet/withdrawals') as List? ?? [];
      forecast = await api.get('/wallet/forecast') as List? ?? [];
    } catch (_) {}
    setState(() {});
  }
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Wallet')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        Text('Pending ${formatKobo(b?['pending_kobo'] ?? 0)}', style: ShortlefyType.price(context)),
        Text('Available ${formatKobo(b?['available_kobo'] ?? 0)}', style: ShortlefyType.price(context, color: ShortlefyColors.verifiedGreen)),
        const Text('Forecast (pending releases)'),
        for (final f in forecast) Text('${f['booking_code']}: ${formatKobo(f['amount_kobo'] ?? 0)} → ${f['available_at']}'),
        for (final e in ledger) ListTile(title: Text("${e['entry_type']} ${formatKobo((e['amount_kobo'] ?? 0) as int)}"), subtitle: Text(e['status'] ?? '')),
        const Divider(),
        const Text('Withdrawals (pending → success/failed)'),
        for (final w in withdrawals) ListTile(title: Text('${formatKobo(w['amount_kobo'] ?? 0)} → ${w['bank_name']} ${w['account_number']}'), subtitle: Text('${w['status']} · ${w['provider']}')),
        const Divider(),
        const Text('Security: set a 6-digit withdrawal PIN (verified server-side on every withdrawal).'),
        Row(children: [Expanded(child: TextField(controller: pinCtl, keyboardType: TextInputType.number, obscureText: true, decoration: const InputDecoration(hintText: 'New 6-digit PIN'))),
          IconButton(icon: const Icon(Icons.lock), onPressed: () async {
            final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
            try {
              await api.post('/account/withdrawal-pin', {'pin': pinCtl.text});
              if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('PIN set.')));
            } catch (e) { if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'))); }
          })]),
      ]),
    );
  }
}
