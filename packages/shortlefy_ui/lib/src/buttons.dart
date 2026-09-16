import 'package:flutter/material.dart';
import 'colors.dart';

/// Single themed button set — no raw Material buttons on screens.
class ShortlefyButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool primary;
  final bool destructive;
  const ShortlefyButton({super.key, required this.label, this.onPressed, this.primary = true, this.destructive = false});

  @override
  Widget build(BuildContext context) {
    final bg = destructive
        ? ShortlefyColors.alertTerracotta
        : primary
            ? ShortlefyColors.champagneGold
            : Colors.transparent;
    return SizedBox(
      height: 52,
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: bg,
          foregroundColor: primary || destructive ? Colors.white : ShortlefyColors.deepGold,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: primary || destructive ? BorderSide.none : const BorderSide(color: ShortlefyColors.champagneGold),
          ),
          elevation: 0,
        ),
        child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
      ),
    );
  }
}
