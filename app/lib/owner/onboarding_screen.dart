import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shortlefy_ui/shortlefy_ui.dart';
import '../core/providers.dart';

// Owner onboarding (§8.1) as a real stepper: host profile -> NIN/BVN ->
// bank account (server-resolved, never trusted manual entry) -> Host Terms ->
// pending_review confirmation. Every step guards errors with snackbars and
// shows its own loading state — no silent failures, no dead buttons.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});
  @override ConsumerState<OnboardingScreen> createState() => _OState();
}
class _OState extends ConsumerState<OnboardingScreen> {
  int step = 0;
  String status = '';
  bool busy = false;
  bool isBusiness = false;
  String kycType = 'nin';
  final bankCode = TextEditingController();
  final bankName = TextEditingController();
  final acct = TextEditingController();
  final kyc = TextEditingController();

  static const _labels = ['Host profile', 'Verification', 'Bank account', 'Host terms'];

  @override
  void dispose() {
    bankCode.dispose(); bankName.dispose(); acct.dispose(); kyc.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() fn) async {
    setState(() => busy = true);
    try {
      await fn();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _host() => _run(() async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    final r = await api.post('/owners/become-host', {'is_business': isBusiness});
    setState(() { status = 'host: ${r['onboarding_status']}'; step = 1; });
  });

  Future<void> _verify() => _run(() async {
    if (kyc.text.trim().isEmpty) throw Exception('Enter your $kycType number first.');
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    final r = await api.post('/identity/verify', {'type': kycType, 'value': kyc.text.trim()});
    setState(() { status = 'kyc verified=${r['verified']}'; if (r['verified'] == true) step = 2; });
    if (r['verified'] != true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Verification pending review.')));
    }
  });

  Future<void> _bank() => _run(() async {
    if (acct.text.trim().isEmpty) throw Exception('Enter your account number first.');
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    final r = await api.post('/owners/bank-accounts', {'bank_code': bankCode.text.trim(), 'bank_name': bankName.text.trim(), 'account_number': acct.text.trim()});
    setState(() { status = 'bank verified=${r['is_verified']}'; step = 3; });
  });

  Future<void> _terms() => _run(() async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    final r = await api.post('/owners/accept-host-terms', {});
    setState(() { status = 'status: ${r['onboarding_status']}'; });
  });

  bool get _submitted => status.contains('pending_review');

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Become a Host')),
      backgroundColor: ShortlefyColors.canvas,
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 40), children: [
        if (status.isNotEmpty)
          Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(status, style: const TextStyle(fontSize: 12, color: Colors.grey))),
        Row(children: [
          for (var k = 0; k < 4; k++) ...[
            Expanded(child: Column(children: [
              Container(height: 6,
                decoration: BoxDecoration(color: k <= step ? ShortlefyColors.maroon : ShortlefyColors.line, borderRadius: BorderRadius.circular(3))),
              const SizedBox(height: 4),
              Text(_labels[k],
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: k <= step ? ShortlefyColors.maroon : Colors.grey)),
            ])),
            if (k < 3) const SizedBox(width: 6),
          ],
        ]),
        const SizedBox(height: 4),
        Text('Step ${step + 1} of 4', style: const TextStyle(color: Colors.grey, fontSize: 12)),
        const SizedBox(height: 16),
        if (_submitted)
          Container(padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
            child: const Column(children: [
              Icon(Icons.check_circle, color: ShortlefyColors.navy, size: 64),
              SizedBox(height: 12),
              Text('Application submitted', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: ShortlefyColors.navy)),
              SizedBox(height: 6),
              Text('Admin review typically takes 24–48 hours. Watch Overview → Verification notes for the decision.',
                  textAlign: TextAlign.center, style: TextStyle(color: Colors.grey)),
            ])),
        if (!_submitted && busy) const Center(child: CircularProgressIndicator(color: ShortlefyColors.maroon)),
        if (!_submitted && !busy && step == 0)
          Container(padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Hosting as an individual or a registered business?', style: TextStyle(fontSize: 13, color: Colors.grey)),
              RadioGroup<bool>(
                groupValue: isBusiness,
                onChanged: (v) => setState(() => isBusiness = v ?? false),
                child: Row(children: [
                  Expanded(child: RadioListTile<bool>(value: false, title: const Text('Individual', style: TextStyle(fontSize: 14)))),
                  Expanded(child: RadioListTile<bool>(value: true, title: const Text('Business', style: TextStyle(fontSize: 14)))),
                ]),
              ),
              ShortlefyButton(label: 'Create host profile', onPressed: _host),
            ])),
        if (!_submitted && !busy && step == 1)
          Container(padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Identity verification — NIN or BVN.', style: TextStyle(fontSize: 13, color: Colors.grey)),
              const SizedBox(height: 8),
              Row(children: [
                DropdownButton<String>(value: kycType,
                  items: const [DropdownMenuItem(value: 'nin', child: Text('NIN')), DropdownMenuItem(value: 'bvn', child: Text('BVN'))],
                  onChanged: (v) => setState(() => kycType = v!)),
                const SizedBox(width: 8),
                Expanded(child: TextField(controller: kyc, keyboardType: TextInputType.number, decoration: InputDecoration(hintText: kycType.toUpperCase()))),
                IconButton(icon: const Icon(Icons.arrow_forward, color: ShortlefyColors.navy), onPressed: _verify),
              ]),
            ])),
        if (!_submitted && !busy && step == 2)
          Container(padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
            child: Column(children: [
              const Text('Payout bank — resolved against the account name server-side.', style: TextStyle(fontSize: 13, color: Colors.grey)),
              const SizedBox(height: 8),
              TextField(controller: bankCode, decoration: const InputDecoration(hintText: 'Bank code')),
              TextField(controller: bankName, decoration: const InputDecoration(hintText: 'Bank name')),
              TextField(controller: acct, keyboardType: TextInputType.number, decoration: const InputDecoration(hintText: 'Account number')),
              const SizedBox(height: 8),
              ShortlefyButton(label: 'Verify bank account', onPressed: _bank),
            ])),
        if (!_submitted && !busy && step == 3)
          ShortlefyButton(label: 'Accept Host Terms & submit', onPressed: _terms),
      ]));
  }
}
