import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shortlefy_ui/shortlefy_ui.dart';
import '../core/providers.dart';

// Owner onboarding (§8.1) as a real stepper: host profile -> NIN/BVN ->
// bank account (server-resolved, never trusted manual entry) -> Host Terms ->
// pending_review status display.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});
  @override ConsumerState<OnboardingScreen> createState() => _OState();
}
class _OState extends ConsumerState<OnboardingScreen> {
  int step = 0;
  String status = '';
  final bankCode = TextEditingController();
  final bankName = TextEditingController();
  final acct = TextEditingController();
  final kyc = TextEditingController();

  Future<void> _host() async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    final r = await api.post('/owners/become-host', {'is_business': false});
    setState(() { status = 'host: ${r['onboarding_status']}'; step = 1; });
  }
  Future<void> _verify() async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    final r = await api.post('/identity/verify', {'type': 'nin', 'value': kyc.text});
    setState(() { status = 'kyc verified=${r['verified']}'; if (r['verified'] == true) step = 2; });
  }
  Future<void> _bank() async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    final r = await api.post('/owners/bank-accounts', {'bank_code': bankCode.text, 'bank_name': bankName.text, 'account_number': acct.text});
    setState(() { status = 'bank verified=${r['is_verified']}'; step = 3; });
  }
  Future<void> _terms() async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    final r = await api.post('/owners/accept-host-terms', {});
    setState(() { status = 'status: ${r['onboarding_status']}'; });
  }
  @override
  Widget build(BuildContext context) {
    return Scaffold(appBar: AppBar(title: const Text('Become a Host')),
      body: Padding(padding: const EdgeInsets.all(20), child: Column(children: [
        Text(status),
        const SizedBox(height: 8),
        Row(children: [
          for (var k = 0; k < 4; k++) ...[
            Expanded(child: Container(height: 6,
              decoration: BoxDecoration(color: k <= step ? ShortlefyColors.maroon : ShortlefyColors.line, borderRadius: BorderRadius.circular(3)))),
            if (k < 3) const SizedBox(width: 6),
          ],
        ]),
        Text('Step ${step + 1} of 4', style: const TextStyle(color: Colors.grey, fontSize: 12)),
        const SizedBox(height: 12),
        if (step == 0) ShortlefyButton(label: 'Create host profile', onPressed: _host),
        if (step == 1) Row(children: [Expanded(child: TextField(controller: kyc, decoration: const InputDecoration(hintText: 'NIN'))), IconButton(icon: const Icon(Icons.arrow_forward), onPressed: _verify)]),
        if (step == 2) Column(children: [TextField(controller: bankCode, decoration: const InputDecoration(hintText: 'Bank code')), TextField(controller: bankName, decoration: const InputDecoration(hintText: 'Bank name')), TextField(controller: acct, decoration: const InputDecoration(hintText: 'Account number')), ShortlefyButton(label: 'Verify bank account', onPressed: _bank)]),
        if (step == 3) ShortlefyButton(label: 'Accept Host Terms & submit', onPressed: _terms),
      ])));
  }
}
