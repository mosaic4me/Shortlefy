import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/providers.dart';

// Profile: identity verification (NIN/BVN pre-first-payment), payment methods,
// role switcher (guest<->owner on one account), NDPA deletion request (§15.4).
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final role = ref.watch(roleProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        const Text('Identity: verify with NIN/BVN before first payment.'),
        const Text('Role switcher: one account, guest + owner profiles.'),
        DropdownButton<AppRole>(value: role, items: const [DropdownMenuItem(value: AppRole.guest, child: Text('Guest')), DropdownMenuItem(value: AppRole.owner, child: Text('Owner')), DropdownMenuItem(value: AppRole.admin, child: Text('Admin'))], onChanged: (v) { if (v != null) ref.read(roleProvider.notifier).state = v; }),
        const Text('Settings: display currency (cosmetic; charges always NGN), NDPA data deletion request.'),
      ]),
    );
  }
}
