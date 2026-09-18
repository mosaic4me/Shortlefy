import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shortlefy_ui/shortlefy_ui.dart';

void main() {
  test('amenityGlyph maps only present-amenity codes, null otherwise', () {
    expect(amenityGlyph('wifi'), Icons.wifi);
    expect(amenityGlyph('pool_shared'), Icons.pool);
    expect(amenityGlyph('pool_private'), Icons.pool);
    expect(amenityGlyph('gym'), Icons.fitness_center);
    expect(amenityGlyph('no_such_code'), isNull);
    expect(amenityGlyph(''), isNull);
  });

  testWidgets('video card shows play badge, never a broken frame', (w) async {
    await w.pumpWidget(MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: PropertyCard(
        title: 'Reel Flat', neighborhood: 'VI', priceLabel: '₦30000.00/night',
        isVideo: true, amenityCodes: const ['wifi', 'gym', 'nope'],
      ))),
    ));
    expect(find.byIcon(Icons.play_arrow), findsOneWidget);
    expect(find.byIcon(Icons.wifi), findsOneWidget);
    expect(find.byIcon(Icons.fitness_center), findsOneWidget);
  });

  testWidgets('photo card without image shows placeholder, glyphs capped', (w) async {
    await w.pumpWidget(MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: PropertyCard(
        title: 'No Photo', neighborhood: 'Yaba', priceLabel: '₦10000.00/night',
        amenityCodes: const ['wifi', 'gym', 'pool_shared', 'ac', 'power_24h'],
      ))),
    ));
    expect(find.byIcon(Icons.photo), findsOneWidget);
    // take(3): wifi, gym, pool — ac/power beyond the cap stay out.
    expect(find.byIcon(Icons.wifi), findsOneWidget);
    expect(find.byIcon(Icons.ac_unit), findsNothing);
  });
}
