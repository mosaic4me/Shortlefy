import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/providers.dart';

// Profile: NIN/BVN verification (required pre-first-payment), role switcher,
// display-currency preference (cosmetic; charges always NGN).
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});
  @override ConsumerState<ProfileScreen> createState() => _PState();
}
class _PState extends ConsumerState<ProfileScreen> {
  final kycCtl = TextEditingController();
  String kycType = 'nin';
  String kycMsg = '';
  Future<void> _verify() async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    try {
      final r = await api.post('/identity/verify', {'type': kycType, 'value': kycCtl.text});
      setState(() => kycMsg = (r['verified'] == true) ? 'Verified ✓' : 'Pending review (or stub key — see BUILD_LOG).');
    } catch (e) { setState(() => kycMsg = e.toString()); }
  }
  @override
  Widget build(BuildContext context, ) {
    final role = ref.watch(roleProvider);
    return Scaffold(appBar: AppBar(title: const Text('Profile')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        const Text('Identity verification (NIN/BVN) — required before first payment.'),
        Row(children: [
          DropdownButton<String>(value: kycType, items: const [DropdownMenuItem(value: 'nin', child: Text('NIN')), DropdownMenuItem(value: 'bvn', child: Text('BVN'))], onChanged: (v) => setState(() => kycType = v!)),
          Expanded(child: TextField(controller: kycCtl, decoration: const InputDecoration(hintText: 'ID number'))),
          IconButton(icon: const Icon(Icons.verified_user), onPressed: _verify),
        ]),
        Text(kycMsg),
        const SizedBox(height: 16),
        const Text('Role switcher — one account, guest + owner profiles.'),
        DropdownButton<AppRole>(value: role, items: const [DropdownMenuItem(value: AppRole.guest, child: Text('Guest')), DropdownMenuItem(value: AppRole.owner, child: Text('Owner')), DropdownMenuItem(value: AppRole.admin, child: Text('Admin'))], onChanged: (v) { if (v != null) ref.read(roleProvider.notifier).state = v; }),
        const SizedBox(height: 16),
        const Text('Privacy (NDPA): request deletion of your data.'),
        TextButton(onPressed: () async {
          final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
          await api.post('/account/deletion-request', {});
          if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Deletion request recorded. ID documents purged on admin handling.')));
        }, child: const Text('Request data deletion')),
      ]));
  }
}
