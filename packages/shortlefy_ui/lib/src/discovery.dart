import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'colors.dart';

// Reference-standard discovery components (§7 guest app).
//
// Design mapping (recorded decision): layout, spacing, radii and composition
// follow the approved reference pixel-faithfully; color/type map onto Shortlefy
// tokens — ivory canvas, ink text, champagne-gold accents, obsidian pill CTAs
// (reference black), Fraunces serif headings per blueprint §9.2 (which outranks
// the reference grotesque). No fake-AI copy: "smart" surfaces query real data.

/// Floating pill bottom nav (reference): white stadium bar, active item is an
/// obsidian circle with a white glyph; inactive glyphs are warm grey.
class FloatingNav extends StatelessWidget {
  final int index;
  final ValueChanged<int> onTap;
  final List<IconData> icons;
  final List<String> labels;
  const FloatingNav({super.key, required this.index, required this.onTap,
    this.icons = _defaultIcons, this.labels = _defaultLabels});

  static const _defaultIcons = [Icons.home_filled, Icons.card_travel, Icons.favorite_border, Icons.inbox_outlined, Icons.person_outline];
  static const _defaultLabels = ['Discover', 'Trips', 'Wishlist', 'Inbox', 'Profile'];

  static const ownerIcons = [Icons.dashboard, Icons.apartment, Icons.calendar_month, Icons.wallet, Icons.inbox];
  static const ownerLabels = ['Overview', 'Properties', 'Calendar', 'Wallet', 'Inbox'];

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(24, 0, 24, 22),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(32),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.10), blurRadius: 24, offset: const Offset(0, 10))],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (var i = 0; i < icons.length; i++)
            GestureDetector(
              onTap: () => onTap(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: i == index ? ShortlefyColors.navy : Colors.transparent,
                ),
                child: Icon(icons[i], color: i == index ? Colors.white : ShortlefyColors.bone, size: 24, semanticLabel: labels[i]),
              ),
            ),
        ],
      ),
    );
  }
}

/// Search pill (reference): white stadium field, sparkle lead, tuner trailing.
class SearchPill extends StatelessWidget {
  final TextEditingController controller;
  final VoidCallback onTune;
  final ValueChanged<String> onChanged;
  final VoidCallback onSubmit;
  const SearchPill({super.key, required this.controller, required this.onTune, required this.onChanged, required this.onSubmit});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.only(left: 6, right: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 16, offset: const Offset(0, 6))],
      ),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        onSubmitted: (_) => onSubmit(),
        decoration: InputDecoration(
          prefixIcon: const Icon(Icons.auto_awesome, color: ShortlefyColors.maroon, size: 20),
          suffixIcon: IconButton(icon: const Icon(Icons.tune, color: ShortlefyColors.navy), onPressed: onTune),
          hintText: 'Smart search stays…',
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 16),
        ),
      ),
    );
  }
}

/// Single stat tile used by [StatTrio]: pale tile, outline glyph, grey caption,
/// bold value — exactly the reference trio rhythm.
class StatTile extends StatelessWidget {
  final IconData icon;
  final String caption;
  final String value;
  const StatTile({super.key, required this.icon, required this.caption, required this.value});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        decoration: BoxDecoration(color: const Color(0xFFF4F3F0), borderRadius: BorderRadius.circular(16)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 20, color: ShortlefyColors.ink),
          const SizedBox(height: 6),
          Text(caption, style: const TextStyle(fontSize: 11, color: Colors.grey)),
          Text(value, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: ShortlefyColors.ink)),
        ]),
      ),
    );
  }
}

/// Three stat tiles with 8px gutters (reference rhythm).
class StatTrio extends StatelessWidget {
  final List<StatTile> tiles;
  const StatTrio({super.key, required this.tiles});
  @override
  Widget build(BuildContext context) {
    return Row(children: [for (var i = 0; i < tiles.length; i++) ...[tiles[i], if (i < tiles.length - 1) const SizedBox(width: 8)]]);
  }
}

/// Section header row: serif title left, quiet action right (reference).
class SectionHeader extends StatelessWidget {
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;
  const SectionHeader({super.key, required this.title, this.actionLabel, this.onAction});

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      Text(title, style: GoogleFonts.sora(fontSize: 18, fontWeight: FontWeight.w700, color: ShortlefyColors.navy)),
      const Spacer(),
      if (actionLabel != null) GestureDetector(onTap: onAction, child: Text(actionLabel!, style: const TextStyle(fontSize: 13, color: Colors.grey))),
    ]);
  }
}

/// Stadium CTA pair (reference): hollow Schedule + solid obsidian Book Now.
class ShortlefyPill extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool primary;
  const ShortlefyPill({super.key, required this.label, this.onPressed, this.primary = true});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: SizedBox(
        height: 54,
        child: ElevatedButton(
          onPressed: onPressed,
          style: ElevatedButton.styleFrom(
            backgroundColor: primary ? ShortlefyColors.navy : Colors.white,
            foregroundColor: primary ? Colors.white : ShortlefyColors.navy,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(28),
              side: primary ? BorderSide.none : const BorderSide(color: ShortlefyColors.line),
            ),
            elevation: 0,
          ),
          child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
        ),
      ),
    );
  }
}

/// Round glass chip floating over photography (reference "Prime Rent" tag).
class PhotoChip extends StatelessWidget {
  final IconData icon;
  final String label;
  const PhotoChip({super.key, required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.88),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 15, color: ShortlefyColors.maroon),
        const SizedBox(width: 5),
        Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: ShortlefyColors.navy)),
      ]),
    );
  }
}

/// Black circular arrow button floating over photography (reference).
class PhotoArrowButton extends StatelessWidget {
  final VoidCallback onTap;
  const PhotoArrowButton({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: const BoxDecoration(shape: BoxShape.circle, color: ShortlefyColors.navy),
        child: const Icon(Icons.north_east, color: Colors.white, size: 20),
      ),
    );
  }
}

/// White circular icon button floating over photography (reference back/menu).
class PhotoCircleButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const PhotoCircleButton({super.key, required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white,
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.10), blurRadius: 12)],
        ),
        child: Icon(icon, color: ShortlefyColors.ink, size: 20),
      ),
    );
  }
}
