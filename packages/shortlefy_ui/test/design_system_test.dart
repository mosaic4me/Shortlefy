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

  test('guest theme is ivory-first, owner theme obsidian-first', () {
    expect(ShortlefyTheme.guest().scaffoldBackgroundColor, ShortlefyColors.ivory);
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

  testWidgets('VerifiedBadge is green, never gold', (w) async {
    await w.pumpWidget(const MaterialApp(home: Scaffold(body: VerifiedBadge())));
    expect(find.text('Verified'), findsOneWidget);
    final icon = w.widget<Icon>(find.byType(Icon));
    expect(icon.color, ShortlefyColors.verifiedGreen);
  });
}
