import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shortlefy/core/providers.dart';

void main() {
  test('defaults: logged out, guest role, localhost API base', () {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    expect(c.read(sessionProvider), isNull);
    expect(c.read(roleProvider), AppRole.guest);
    expect(c.read(apiProvider).baseUrl, 'http://localhost:3000');
  });

  test('role switcher holds a single account across roles (no duplication)', () {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    c.read(sessionProvider.notifier).state = 'tok';
    c.read(roleProvider.notifier).state = AppRole.owner;
    // Same session token survives the role switch — one account, two profiles (§7.1).
    expect(c.read(sessionProvider), 'tok');
    expect(c.read(roleProvider), AppRole.owner);
  });
}
