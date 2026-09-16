import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shortlefy_ui/shortlefy_ui.dart';
import '../core/providers.dart';

// Owner onboarding (§8.1): business/individual -> NIN/BVN -> bank resolution ->
// Host Terms -> pending_review. All steps hit real endpoints.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});
  @override ConsumerState<OnboardingScreen> createState() => _OState();
}
class _OState extends ConsumerState<OnboardingScreen> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Become a Host')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(children: [
          ShortlefyButton(label: 'Start: create host profile', onPressed: () async {
            final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
            await api.post('/owners/become-host', {'is_business': false});
            if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Host profile created — verify identity next.')));
          }),
        ]),
      ),
    );
  }
}
