import 'package:flutter/material.dart';

// Wishlist: saved properties in custom boards (local-first in v1; server boards v1.5).
class WishlistScreen extends StatelessWidget {
  const WishlistScreen({super.key});
  @override Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: const Text('Wishlist')), body: const Center(child: Text('Saved properties, organized into boards.')));
}
