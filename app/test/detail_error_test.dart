import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shortlefy/core/api_client.dart';
import 'package:shortlefy/core/providers.dart';
import 'package:shortlefy/guest/property_detail_screen.dart';

// Dead-network detail must show a designed error + retry — never a grey page.
void main() {
  testWidgets('detail shows retry UI when the API is unreachable', (w) async {
    final failing = MockClient((_) async => http.Response('down', 500));
    await w.pumpWidget(ProviderScope(
      overrides: [
        apiProvider.overrideWithValue(ApiClient(baseUrl: 'http://x', client: failing)),
        sessionProvider.overrideWith((_) => 'tok'),
      ],
      child: const MaterialApp(home: PropertyDetailScreen(id: 'nope')),
    ));
    await w.pumpAndSettle();
    expect(find.text('Couldn’t load this stay.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });
}
