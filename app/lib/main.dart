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

void main() => runApp(const ProviderScope(child: ShortlefyApp()));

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
      body: tabs[i],
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: i,
        onTap: (v) => setState(() => i = v),
        type: BottomNavigationBarType.fixed,
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.explore), label: 'Discover'),
          BottomNavigationBarItem(icon: Icon(Icons.card_travel), label: 'Trips'),
          BottomNavigationBarItem(icon: Icon(Icons.favorite_border), label: 'Wishlist'),
          BottomNavigationBarItem(icon: Icon(Icons.inbox), label: 'Inbox'),
          BottomNavigationBarItem(icon: Icon(Icons.person), label: 'Profile'),
        ],
      ),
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
    return Theme(
      data: ShortlefyTheme.owner(),
      child: Scaffold(
        body: tabs[i],
        bottomNavigationBar: BottomNavigationBar(
          currentIndex: i,
          onTap: (v) => setState(() => i = v),
          type: BottomNavigationBarType.fixed,
          backgroundColor: ShortlefyColors.obsidian,
          selectedItemColor: ShortlefyColors.champagneGold,
          unselectedItemColor: ShortlefyColors.bone,
          items: const [
            BottomNavigationBarItem(icon: Icon(Icons.dashboard), label: 'Overview'),
            BottomNavigationBarItem(icon: Icon(Icons.apartment), label: 'Properties'),
            BottomNavigationBarItem(icon: Icon(Icons.calendar_month), label: 'Calendar'),
            BottomNavigationBarItem(icon: Icon(Icons.wallet), label: 'Wallet'),
            BottomNavigationBarItem(icon: Icon(Icons.inbox), label: 'Inbox'),
          ],
        ),
      ),
    );
  }
}
