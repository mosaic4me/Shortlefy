import 'package:flutter/material.dart';
import 'package:shortlefy_ui/shortlefy_ui.dart';
import 'main.dart';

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
    Future.delayed(const Duration(milliseconds: 1500), () {
      if (mounted) Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const RoleHome()));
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
