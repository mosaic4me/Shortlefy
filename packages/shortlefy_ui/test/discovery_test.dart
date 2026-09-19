import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shortlefy_ui/shortlefy_ui.dart';

void main() {
  testWidgets('FloatingNav marks active tab navy, taps through + owner set', (w) async {
    var tapped = -1;
    await w.pumpWidget(MaterialApp(home: Scaffold(
      bottomNavigationBar: FloatingNav(index: 0, onTap: (i) => tapped = i),
    )));
    // Active home glyph sits on a navy circle.
    final active = w.widget<AnimatedContainer>(find.byType(AnimatedContainer).first);
    expect((active.decoration as BoxDecoration).color, ShortlefyColors.navy);
    await w.tap(find.bySemanticsLabel('Trips'));
    expect(tapped, 1);
    // Owner icon set renders 5 items too.
    await w.pumpWidget(MaterialApp(home: Scaffold(
      bottomNavigationBar: FloatingNav(index: 2, onTap: (_) {}, icons: FloatingNav.ownerIcons, labels: FloatingNav.ownerLabels),
    )));
    expect(find.bySemanticsLabel('Calendar'), findsOneWidget);
  });
  testWidgets('SearchPill has sparkle lead + tuner action', (w) async {
    var tuned = false;
    await w.pumpWidget(MaterialApp(home: Scaffold(body: SearchPill(
      controller: TextEditingController(), onTune: () => tuned = true, onChanged: (_) {}, onSubmit: () {},
    ))));
    expect(find.byIcon(Icons.auto_awesome), findsOneWidget);
    await w.tap(find.byIcon(Icons.tune));
    expect(tuned, true);
  });

  testWidgets('StatTrio lays out three tiles with captions', (w) async {
    await w.pumpWidget(const MaterialApp(home: Scaffold(body: SingleChildScrollView(child: StatTrio(tiles: [
      StatTile(icon: Icons.bed, caption: 'Rooms', value: '5 Bed'),
      StatTile(icon: Icons.square_foot, caption: 'Area', value: '400 m²'),
      StatTile(icon: Icons.garage, caption: 'Parking', value: 'Dual'),
    ])))));
    expect(find.text('Rooms'), findsOneWidget);
    expect(find.text('5 Bed'), findsOneWidget);
    expect(find.text('Dual'), findsOneWidget);
  });

  testWidgets('SectionHeader + pills render and respond', (w) async {
    var booked = false;
    await w.pumpWidget(MaterialApp(home: Scaffold(body: Column(children: [
      const SectionHeader(title: 'Recommendation', actionLabel: 'See All'),
      Row(children: [ShortlefyPill(label: 'Schedule', primary: false, onPressed: () {}), ShortlefyPill(label: 'Book Now', onPressed: () => booked = true)]),
    ]))));
    expect(find.text('Recommendation'), findsOneWidget);
    expect(find.text('See All'), findsOneWidget);
    await w.tap(find.text('Book Now'));
    expect(booked, true);
  });

  testWidgets('Photo overlays render (chip + arrow + circle button)', (w) async {
    var tapped = false;
    await w.pumpWidget(MaterialApp(home: Scaffold(body: Column(children: [
      const PhotoChip(icon: Icons.local_fire_department, label: 'Prime Rent'),
      PhotoArrowButton(onTap: () => tapped = true),
      PhotoCircleButton(icon: Icons.arrow_back, onTap: () {}),
    ]))));
    expect(find.text('Prime Rent'), findsOneWidget);
    await w.tap(find.byIcon(Icons.north_east));
    expect(tapped, true);
  });

  testWidgets('ConciergeSheet wires actions + ask bar', (w) async {    var action = '';
    var asked = false;
    await w.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: ConciergeSheet(
      onClose: () {}, onNearby: () => action = 'nearby', onSmartSearch: () => action = 'smart',
      onPriceInsights: () => action = 'price', askCtl: TextEditingController(), onAsk: () => asked = true,
    )))));
    expect(find.text('Concierge'), findsOneWidget);
    expect(find.text('Nearby Homes'), findsOneWidget);
    await w.tap(find.text('Nearby Homes'));
    expect(action, 'nearby');
    await w.enterText(find.byType(TextField), 'hello');
    await w.tap(find.byIcon(Icons.send_outlined));
    expect(asked, true);
  });

  testWidgets('ConciergeOrb renders at requested size', (w) async {
    await w.pumpWidget(const MaterialApp(home: Scaffold(body: ConciergeOrb(size: 120))));
    final box = w.getSize(find.byType(ConciergeOrb));
    expect(box.width, 120);
  });

  testWidgets('DiscoverSkeleton fills content shape while loading', (w) async {
    await w.pumpWidget(const MaterialApp(home: Scaffold(body: SingleChildScrollView(child: DiscoverSkeleton()))));
    expect(find.byType(SkeletonBox), findsWidgets);
  });

  testWidgets('EmptyState shows icon/title/subtitle, StatusPill maps states', (w) async {
    await w.pumpWidget(const MaterialApp(home: Scaffold(body: SingleChildScrollView(child: Column(children: [
      EmptyState(icon: Icons.search_off, title: 'Nothing here', subtitle: 'Try again later.'),
      StatusPill(status: 'confirmed'),
      StatusPill(status: 'disputed'),
    ])))));
    expect(find.text('Nothing here'), findsOneWidget);
    expect(find.text('Try again later.'), findsOneWidget);
    expect(find.text('confirmed'), findsOneWidget);
    expect(find.text('disputed'), findsOneWidget);
  });
}
