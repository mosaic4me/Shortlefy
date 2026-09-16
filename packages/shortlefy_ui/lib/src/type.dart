import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

// ASSUMPTION (§9.2): Fraunces (display serif) + Inter (body grotesque) — closest
// license-appropriate Google Fonts. Prices always tabular figures.
class ShortlefyType {
  static TextStyle displayLarge(BuildContext c) => GoogleFonts.fraunces(
      fontSize: 32, fontWeight: FontWeight.w600, height: 1.1, color: Theme.of(c).colorScheme.onSurface);
  static TextStyle displayMedium(BuildContext c) => GoogleFonts.fraunces(
      fontSize: 24, fontWeight: FontWeight.w600, height: 1.2, color: Theme.of(c).colorScheme.onSurface);
  static TextStyle titleSerif(BuildContext c, {double size = 20}) =>
      GoogleFonts.fraunces(fontSize: size, fontWeight: FontWeight.w600, color: Theme.of(c).colorScheme.onSurface);
  static TextStyle body(BuildContext c) => GoogleFonts.inter(fontSize: 14, height: 1.5, color: Theme.of(c).colorScheme.onSurface);
  static TextStyle caption(BuildContext c) =>
      GoogleFonts.inter(fontSize: 12, color: Theme.of(c).colorScheme.onSurface.withValues(alpha: 0.65));
  static TextStyle price(BuildContext c, {double size = 16, Color? color}) => GoogleFonts.inter(
      fontSize: size, fontWeight: FontWeight.w700, color: color, fontFeatures: const [FontFeature.tabularFigures()]);
}
