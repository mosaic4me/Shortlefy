import 'package:flutter/material.dart';
import 'colors.dart';

// Concierge sheet (reference screen 3), adapted to Shortlefy requirements:
// the orb + panel language is kept pixel-faithful, but every action is wired
// to a REAL destination (Principle 4 — no fake-AI claims, no mocked answers).
// Nearby → instant-book search · Smart search → filter sheet · Price insights →
// market-median analytics. The ask bar opens a support thread.

/// Iridescent orb: layered radial glows kept restrained (gold-pearl, not rainbow).
class ConciergeOrb extends StatelessWidget {
  final double size;
  const ConciergeOrb({super.key, this.size = 120});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(colors: [
                const Color(0xFFE9D9F2).withValues(alpha: 0.9),
                const Color(0xFFF6E8C8).withValues(alpha: 0.55),
                Colors.transparent,
              ]),
            ),
          ),
          Container(
            width: size * 0.62,
            height: size * 0.62,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const RadialGradient(
                center: Alignment(-0.3, -0.4),
                colors: [Colors.white, Color(0xFFEFE3F4), Color(0xFFD9C6EC)],
              ),
              boxShadow: [BoxShadow(color: const Color(0xFFD9C6EC).withValues(alpha: 0.6), blurRadius: 24)],
            ),
          ),
        ],
      ),
    );
  }
}

/// One concierge action tile (reference mini cards).
class ConciergeAction extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  const ConciergeAction({super.key, required this.icon, required this.title, required this.subtitle, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: ShortlefyColors.bone.withValues(alpha: 0.6)),
          ),
          child: Column(children: [
            Icon(icon, size: 22, color: ShortlefyColors.ink),
            const SizedBox(height: 8),
            Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: ShortlefyColors.ink)),
            Text(subtitle, textAlign: TextAlign.center, style: const TextStyle(fontSize: 10, color: Colors.grey)),
          ]),
        ),
      ),
    );
  }
}

/// Bottom concierge panel (reference): title + close, orb, serif headline,
/// three wired actions, ask bar (opens a real support thread).
class ConciergeSheet extends StatelessWidget {
  final VoidCallback onClose;
  final VoidCallback onNearby;
  final VoidCallback onSmartSearch;
  final VoidCallback onPriceInsights;
  final TextEditingController askCtl;
  final VoidCallback onAsk;
  const ConciergeSheet({
    super.key,
    required this.onClose,
    required this.onNearby,
    required this.onSmartSearch,
    required this.onPriceInsights,
    required this.askCtl,
    required this.onAsk,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          const Text('Concierge', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: ShortlefyColors.ink)),
          const Spacer(),
          GestureDetector(onTap: onClose, child: const Icon(Icons.close, color: ShortlefyColors.ink)),
        ]),
        const SizedBox(height: 4),
        const ConciergeOrb(size: 110),
        const SizedBox(height: 8),
        const Text('Finds Your\nPerfect Place Faster',
            textAlign: TextAlign.center,
            style: TextStyle(fontFamily: 'Fraunces', fontSize: 26, fontWeight: FontWeight.w600, height: 1.15, color: ShortlefyColors.ink)),
        const SizedBox(height: 16),
        Row(children: [
          ConciergeAction(icon: Icons.home_outlined, title: 'Nearby Homes', subtitle: 'Instant-book finder', onTap: onNearby),
          const SizedBox(width: 10),
          ConciergeAction(icon: Icons.search, title: 'Smart Search', subtitle: 'Full filters', onTap: onSmartSearch),
          const SizedBox(width: 10),
          ConciergeAction(icon: Icons.savings_outlined, title: 'Price Insights', subtitle: 'Market medians', onTap: onPriceInsights),
        ]),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.only(left: 6, right: 6),
          decoration: BoxDecoration(color: const Color(0xFFF4F3F0), borderRadius: BorderRadius.circular(28)),
          child: Row(children: [
            const Padding(padding: EdgeInsets.all(8), child: Icon(Icons.add, color: ShortlefyColors.ink)),
            Expanded(child: TextField(controller: askCtl, decoration: const InputDecoration(hintText: 'Ask anything…', border: InputBorder.none))),
            GestureDetector(
              onTap: onAsk,
              child: Container(width: 44, height: 44,
                decoration: const BoxDecoration(shape: BoxShape.circle, color: ShortlefyColors.obsidian),
                child: const Icon(Icons.send_outlined, color: Colors.white, size: 20)),
            ),
          ]),
        ),
      ]),
    );
  }
}
