import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shortlefy_ui/shortlefy_ui.dart';
import 'core/providers.dart';
import 'guest/discover_screen.dart';
import 'guest/trips_screen.dart';
import 'guest/inbox_screen.dart';
import 'guest/profile_screen.dart';
import 'guest/wishlist_screen.dart';
import 'owner/overview_screen.dart';
import 'owner/properties_screen.dart';
import 'owner/calendar_screen.dart';
import 'owner/wallet_screen.dart';
import 'owner/owner_inbox_screen.dart';
import 'admin/admin_shell.dart';
import 'splash_screen.dart';

void main() {
  // Designed safety net: a build failure anywhere renders a branded error card
  // with a way back — never a dead grey screen.
  ErrorWidget.builder = (details) => Material(
    color: ShortlefyColors.canvas,
    child: Center(child: Padding(padding: const EdgeInsets.all(32), child: Column(mainAxisSize: MainAxisSize.min, children: const [
      Icon(Icons.sentiment_dissatisfied_outlined, size: 48, color: ShortlefyColors.maroon),
      SizedBox(height: 12),
      Text('Something didn’t load', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: ShortlefyColors.navy)),
      SizedBox(height: 6),
      Text('Check your connection and try again.', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey)),
    ]))),
  );
  runApp(const ProviderScope(child: ShortlefyApp()));
}

class ShortlefyApp extends ConsumerWidget {
  const ShortlefyApp({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp(title: 'Shortlefy', theme: ShortlefyTheme.guest(), home: const SplashScreen());
  }
}

class RoleHome extends ConsumerWidget {
  const RoleHome({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Browsing is open pre-login (§7.1: verification gates first payment, not browsing).
    // Profile surfaces AuthScreen when logged out; login stores the session token.
    final role = ref.watch(roleProvider);
    if (role == AppRole.admin) return const AdminShell();
    if (role == AppRole.owner) return const OwnerShell();
    return const GuestShell();
  }
}

class GuestShell extends StatefulWidget {
  const GuestShell({super.key});
  @override State<GuestShell> createState() => _GuestShellState();
}

class _GuestShellState extends State<GuestShell> {
  int i = 0;
  final tabs = const [DiscoverScreen(), TripsScreen(), WishlistScreen(), InboxScreen(), ProfileScreen()];
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      body: tabs[i],
      bottomNavigationBar: FloatingNav(index: i, onTap: (v) => setState(() => i = v)),
    );
  }
}

class OwnerShell extends StatefulWidget {
  const OwnerShell({super.key});
  @override State<OwnerShell> createState() => _OwnerShellState();
}

class _OwnerShellState extends State<OwnerShell> {
  int i = 0;
  final tabs = const [OverviewScreen(), PropertiesScreen(), CalendarScreen(), WalletScreen(), OwnerInboxScreen()];
  @override
  Widget build(BuildContext context) {
    // Unified standard: same canvas + floating pill nav as guest (navy/maroon).
    return Scaffold(
      extendBody: true,
      backgroundColor: ShortlefyColors.canvas,
      body: tabs[i],
      bottomNavigationBar: FloatingNav(index: i, onTap: (v) => setState(() => i = v),
        icons: FloatingNav.ownerIcons, labels: FloatingNav.ownerLabels),
    );
  }
}
