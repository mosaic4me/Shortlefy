import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

// ASSUMPTION (§9.2): Fraunces (display serif) + Inter (body grotesque) — closest
// license-appropriate Google Fonts. Prices always tabular figures.
//
// USER-APP OVERRIDE (operator directive, session 20): guest headings use Sora,
// the geometric grotesque matching the approved reference pixel-faithfully.
// Fraunces remains exported for owner/brand surfaces.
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

  /// Reference-standard guest display stack (Sora, tight, extrabold).
  static TextStyle hero(BuildContext c, {double size = 34}) => GoogleFonts.sora(
      fontSize: size, fontWeight: FontWeight.w800, height: 1.08, letterSpacing: -0.5,
      color: Theme.of(c).colorScheme.onSurface);
  static TextStyle headline(BuildContext c, {double size = 22}) => GoogleFonts.sora(
      fontSize: size, fontWeight: FontWeight.w700, height: 1.2, letterSpacing: -0.3,
      color: Theme.of(c).colorScheme.onSurface);
  static TextStyle section(BuildContext c) => GoogleFonts.sora(
      fontSize: 18, fontWeight: FontWeight.w700, color: Theme.of(c).colorScheme.onSurface);
}
