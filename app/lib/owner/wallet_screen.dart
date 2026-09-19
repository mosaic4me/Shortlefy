import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shortlefy_ui/shortlefy_ui.dart';
import '../core/providers.dart';
import '../core/api_client.dart';

// Wallet (§8.7) on the unified standard: navy balance hero, withdraw action
// (amount → verified bank → PIN → idempotent transfer with live tracking),
// ledger, forecast, withdrawal history, bank management, PIN security.
class WalletScreen extends ConsumerStatefulWidget {
  const WalletScreen({super.key});
  @override ConsumerState<WalletScreen> createState() => _WState();
}

class _WState extends ConsumerState<WalletScreen> {
  Map<String, dynamic>? b;
  List<dynamic> ledger = [];
  List<dynamic> withdrawals = [];
  List<dynamic> forecast = [];
  List<dynamic> banks = [];
  bool loading = true;
  final pinCtl = TextEditingController();
  final amountCtl = TextEditingController();
  final withdrawPinCtl = TextEditingController();
  final bankCodeCtl = TextEditingController();
  final bankNameCtl = TextEditingController();
  final acctCtl = TextEditingController();
  String? bankId;
  String provider = 'paystack';

  @override void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() => loading = true);
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    try {
      b = Map<String, dynamic>.from(await api.get('/wallet/balances') as Map);
      ledger = await api.get('/wallet/ledger') as List? ?? [];
      withdrawals = await api.get('/wallet/withdrawals') as List? ?? [];
      forecast = await api.get('/wallet/forecast') as List? ?? [];
      try {
        final me = await api.post('/owners/me', {}) as Map? ?? {};
        banks = (me['banks'] as List?) ?? [];
        if (banks.isNotEmpty && bankId == null) bankId = banks.firstWhere((x) => x['is_default'] == true, orElse: () => banks.first)['id'];
      } catch (_) {}
    } catch (_) {}
    if (mounted) setState(() => loading = false);
  }

  Future<void> _withdraw() async {
    if (bankId == null) return;
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    try {
      final kobo = ((double.tryParse(amountCtl.text) ?? 0) * 100).toInt();
      final r = await api.post('/wallet/withdraw', {
        'amount_kobo': kobo, 'bank_account_id': bankId, 'provider': provider,
        if (withdrawPinCtl.text.isNotEmpty) 'pin': withdrawPinCtl.text,
        'idempotency_key': 'w-${DateTime.now().millisecondsSinceEpoch}',
      });
      amountCtl.clear();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Withdrawal ${r['status']} — track it below.')));
      _load();
    } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'))); }
  }

  Future<void> _addBank() async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    try {
      await api.post('/owners/bank-accounts', {'bank_code': bankCodeCtl.text, 'bank_name': bankNameCtl.text, 'account_number': acctCtl.text});
      bankCodeCtl.clear(); bankNameCtl.clear(); acctCtl.clear();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Bank added — name resolved server-side.')));
      _load();
    } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'))); }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ShortlefyColors.canvas,
      appBar: AppBar(title: Text('Wallet', style: ShortlefyType.headline(context, size: 20))),
      body: loading
          ? ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 110), children: const [
              SkeletonBox(height: 120, radius: 22), SizedBox(height: 12), SkeletonBox(height: 200, radius: 18),
            ])
          : ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 110), children: [
              Container(padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(color: ShortlefyColors.navy, borderRadius: BorderRadius.circular(22)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Available now', style: TextStyle(color: Colors.white70, fontSize: 13)),
                  Text(formatKobo(b?['available_kobo'] ?? 0),
                      style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800, fontFeatures: [FontFeature.tabularFigures()])),
                  Text('Pending ${formatKobo(b?['pending_kobo'] ?? 0)} · Held ${formatKobo(b?['held_kobo'] ?? 0)}',
                      style: const TextStyle(color: Colors.white70, fontSize: 12)),
                ])),
              const SizedBox(height: 14),
              const SectionHeader(title: 'Withdraw'),
              const SizedBox(height: 8),
              TextField(controller: amountCtl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Amount ₦')),
              DropdownButton<String>(value: bankId, hint: const Text('Destination bank (verified)'),
                items: [for (final x in banks) DropdownMenuItem(value: x['id'] as String, child: Text('${x['bank_name']} ${x['account_number']}'))],
                onChanged: (v) => setState(() => bankId = v)),
              Row(children: [
                Expanded(child: TextField(controller: withdrawPinCtl, keyboardType: TextInputType.number, obscureText: true, decoration: const InputDecoration(labelText: 'PIN (if set)'))),
                DropdownButton<String>(value: provider, items: const [DropdownMenuItem(value: 'paystack', child: Text('Paystack')), DropdownMenuItem(value: 'monnify', child: Text('Monnify'))], onChanged: (v) => setState(() => provider = v!)),
              ]),
              const SizedBox(height: 8),
              ShortlefyButton(label: 'Withdraw', onPressed: _withdraw),
              const SizedBox(height: 14),
              const SectionHeader(title: 'Forecast'),
              const SizedBox(height: 8),
              for (final f in forecast) Card(child: ListTile(title: Text('${f['booking_code']}'), subtitle: Text('releases ${f['available_at'] ?? 'after check-in'}'), trailing: Text(formatKobo(f['amount_kobo'] ?? 0)))),
              const SizedBox(height: 14),
              const SectionHeader(title: 'Ledger'),
              const SizedBox(height: 8),
              for (final e in ledger.take(30)) ListTile(
                title: Text("${e['entry_type']} ${formatKobo((e['amount_kobo'] ?? 0) as int)}"),
                subtitle: Text('${e['status']}'),
                trailing: _statusDot(e['status'] ?? ''),
              ),
              const SizedBox(height: 14),
              const SectionHeader(title: 'Withdrawals'),
              const SizedBox(height: 8),
              for (final w in withdrawals) Card(child: ListTile(
                title: Text('${formatKobo(w['amount_kobo'] ?? 0)} → ${w['bank_name']}'),
                subtitle: Text('${w['provider']} · ${w['provider_transfer_code'] ?? 'queued'}'),
                trailing: _statusDot(w['status'] ?? ''),
              )),
              const SizedBox(height: 14),
              const SectionHeader(title: 'Bank accounts'),
              const SizedBox(height: 8),
              for (final x in banks) ListTile(
                title: Text('${x['bank_name']} ${x['account_number']}'),
                subtitle: Text('${x['resolved_account_name'] ?? ''}'),
                trailing: x['is_verified'] == true ? const Icon(Icons.verified, color: ShortlefyColors.navy) : const Text('unverified', style: TextStyle(color: Colors.orange)),
              ),
              Row(children: [
                Expanded(child: TextField(controller: bankCodeCtl, decoration: const InputDecoration(hintText: 'Bank code'))),
                Expanded(child: TextField(controller: bankNameCtl, decoration: const InputDecoration(hintText: 'Bank name'))),
                Expanded(child: TextField(controller: acctCtl, keyboardType: TextInputType.number, decoration: const InputDecoration(hintText: 'Account no'))),
                IconButton(icon: const Icon(Icons.add), onPressed: _addBank),
              ]),
              const SizedBox(height: 14),
              const SectionHeader(title: 'Security'),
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

  Widget _statusDot(String s) {
    final c = s == 'success' || s == 'available' ? ShortlefyColors.navy : s == 'failed' ? ShortlefyColors.alertTerracotta : ShortlefyColors.maroon;
    return Container(width: 12, height: 12, decoration: BoxDecoration(shape: BoxShape.circle, color: c));
  }
}
