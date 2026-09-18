import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shortlefy_ui/shortlefy_ui.dart';

void main() {
  test('palette tokens match the §9.1 spec', () {
    expect(ShortlefyColors.champagneGold.toARGB32(), 0xFFC9A25D);
    expect(ShortlefyColors.obsidian.toARGB32(), 0xFF0B0B0D);
    expect(ShortlefyColors.ivory.toARGB32(), 0xFFFAF7F2);
    expect(ShortlefyColors.verifiedGreen.toARGB32(), 0xFF2F6B4F);
    // Trust signals are visually distinct from brand accents.
    expect(ShortlefyColors.verifiedGreen, isNot(ShortlefyColors.champagneGold));
  });

  test('user-app palette override (session 20 directive)', () {
    expect(ShortlefyColors.maroon.toARGB32(), 0xFF49111C);
    expect(ShortlefyColors.navy.toARGB32(), 0xFF14213D);
    expect(ShortlefyColors.canvas.toARGB32(), 0xFFF1F4F8);
    expect(ShortlefyColors.mist.toARGB32(), 0xFFF5F5F7);
    // Trust (navy) is distinct from brand (maroon).
    expect(ShortlefyColors.navy, isNot(ShortlefyColors.maroon));
  });

  test('guest theme is canvas-first with maroon primary, owner theme obsidian-first', () {
    expect(ShortlefyTheme.guest().scaffoldBackgroundColor, ShortlefyColors.canvas);
    expect(ShortlefyTheme.guest().colorScheme.primary, ShortlefyColors.maroon);
    expect(ShortlefyTheme.owner().scaffoldBackgroundColor, ShortlefyColors.obsidian);
  });

  testWidgets('GlassPanel renders its child', (w) async {
    await w.pumpWidget(const MaterialApp(home: GlassPanel(child: Text('sheet'))));
    expect(find.text('sheet'), findsOneWidget);
  });

  testWidgets('PropertyCard shows title, price, booking badge', (w) async {
    await w.pumpWidget(MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: PropertyCard(title: 'Lekki Flat', neighborhood: 'Lekki', priceLabel: '₦25000.00/night', rating: 4.8, reviewCount: 12))),
    ));
    expect(find.text('Lekki Flat'), findsOneWidget);
    expect(find.text('₦25000.00/night'), findsOneWidget);
    expect(find.text('Instant Book'), findsOneWidget);
  });

  testWidgets('VerifiedBadge is navy trust, never brand maroon', (w) async {
    await w.pumpWidget(const MaterialApp(home: Scaffold(body: VerifiedBadge())));
    expect(find.text('Verified'), findsOneWidget);
    final icon = w.widget<Icon>(find.byType(Icon));
    expect(icon.color, ShortlefyColors.navy);
  });
}
