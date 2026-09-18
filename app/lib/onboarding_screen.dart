import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shortlefy_ui/shortlefy_ui.dart';
import 'main.dart';

// First-run preferences (§7.1): display language + display currency BEFORE
// sign-up. Cosmetic only — all charges are NGN. Persisted on-device.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});
  @override State<OnboardingScreen> createState() => _ObState();
}

class _ObState extends State<OnboardingScreen> {
  String language = 'en';
  String currency = 'NGN';

  Future<void> _done() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('display_language', language);
    await prefs.setString('display_currency', currency);
    await prefs.setBool('onboarded', true);
    if (mounted) Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const RoleHome()));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Shortlefy', style: ShortlefyType.displayLarge(context)),
          const Text('Premium stays across Nigeria.'),
          const SizedBox(height: 24),
          const Text('Display language'),
          DropdownButton<String>(value: language, items: const [DropdownMenuItem(value: 'en', child: Text('English')), DropdownMenuItem(value: 'ha', child: Text('Hausa')), DropdownMenuItem(value: 'yo', child: Text('Yorùbá')), DropdownMenuItem(value: 'ig', child: Text('Igbo'))], onChanged: (v) => setState(() => language = v!)),
          const Text('Display currency (cosmetic — charges always NGN)'),
          DropdownButton<String>(value: currency, items: const [DropdownMenuItem(value: 'NGN', child: Text('NGN ₦')), DropdownMenuItem(value: 'USD', child: Text('USD \$')), DropdownMenuItem(value: 'GBP', child: Text('GBP £')), DropdownMenuItem(value: 'EUR', child: Text('EUR €'))], onChanged: (v) => setState(() => currency = v!)),
          const SizedBox(height: 24),
          ShortlefyButton(label: 'Continue', onPressed: _done),
        ]),
      ),
    );
  }
}
