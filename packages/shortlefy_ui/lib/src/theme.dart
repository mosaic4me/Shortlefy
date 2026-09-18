import 'package:flutter/material.dart';
import 'colors.dart';

class ShortlefyTheme {
  static ThemeData guest() {
    final base = ThemeData(useMaterial3: true, scaffoldBackgroundColor: ShortlefyColors.canvas);
    return base.copyWith(
      colorScheme: const ColorScheme.light(
        primary: ShortlefyColors.maroon,
        onPrimary: Colors.white,
        surface: ShortlefyColors.canvas,
        onSurface: ShortlefyColors.navy,
        error: ShortlefyColors.alertTerracotta,
      ),
      appBarTheme: const AppBarTheme(backgroundColor: ShortlefyColors.canvas, foregroundColor: ShortlefyColors.navy, elevation: 0),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: ShortlefyColors.canvas,
        selectedItemColor: ShortlefyColors.maroon,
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
