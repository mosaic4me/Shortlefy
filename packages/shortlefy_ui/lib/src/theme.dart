import 'package:flutter/material.dart';
import 'colors.dart';

class ShortlefyTheme {
  static ThemeData guest() {
    final base = ThemeData(useMaterial3: true, scaffoldBackgroundColor: ShortlefyColors.ivory);
    return base.copyWith(
      colorScheme: const ColorScheme.light(
        primary: ShortlefyColors.champagneGold,
        onPrimary: Colors.white,
        surface: ShortlefyColors.ivory,
        onSurface: ShortlefyColors.ink,
        error: ShortlefyColors.alertTerracotta,
      ),
      appBarTheme: const AppBarTheme(backgroundColor: ShortlefyColors.ivory, foregroundColor: ShortlefyColors.ink, elevation: 0),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: ShortlefyColors.ivory,
        selectedItemColor: ShortlefyColors.deepGold,
        unselectedItemColor: ShortlefyColors.bone,
      ),
    );
  }

  static ThemeData owner() {
    final base = ThemeData(useMaterial3: true, scaffoldBackgroundColor: ShortlefyColors.obsidian);
    return base.copyWith(
      colorScheme: const ColorScheme.dark(
        primary: ShortlefyColors.champagneGold,
        onPrimary: ShortlefyColors.obsidian,
        surface: ShortlefyColors.warmCharcoal,
        onSurface: ShortlefyColors.ivory,
        error: ShortlefyColors.alertTerracotta,
      ),
      appBarTheme: const AppBarTheme(backgroundColor: ShortlefyColors.obsidian, foregroundColor: ShortlefyColors.ivory, elevation: 0),
      cardColor: ShortlefyColors.warmCharcoal,
    );
  }
}
