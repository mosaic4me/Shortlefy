import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shortlefy_ui/shortlefy_ui.dart';
import 'main.dart';
import 'onboarding_screen.dart';

// Splash (§7.1 entry): brand mark, then the role shell. Language/display-currency
// preference lives in Profile (cosmetic; charges always NGN).
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override State<SplashScreen> createState() => _SplashState();
}

class _SplashState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 1500), () async {
      if (!mounted) return;
      // First launch → preference step (§7.1); otherwise straight to the app.
      final prefs = await SharedPreferences.getInstance();
      final next = (prefs.getBool('onboarded') ?? false) ? const RoleHome() : const OnboardingScreen();
      if (mounted) Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => next));
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ShortlefyColors.obsidian,
      body: Center(child: Text('SHORTLEFY', style: ShortlefyType.titleSerif(context, size: 34).copyWith(color: ShortlefyColors.champagneGold))),
    );
  }
}
