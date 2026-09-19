import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shortlefy/splash_screen.dart';

// First-run path: splash -> onboarding (no stored prefs) must render real
// content, never the global error screen.
void main() {
  testWidgets('fresh install lands on onboarding, not the error screen', (w) async {
    SharedPreferences.setMockInitialValues({});
    FlutterError.onError = (d) => throw d.exception;
    await w.pumpWidget(const ProviderScope(child: MaterialApp(home: SplashScreen())));
    await w.pump(const Duration(milliseconds: 500));
    expect(find.text('SHORTLEFY'), findsOneWidget);
    await w.pump(const Duration(seconds: 2));
    await w.pump();
    expect(find.text('Continue'), findsOneWidget);
    expect(find.text('Something didn’t load'), findsNothing);
  });
}
