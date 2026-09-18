import 'package:flutter/material.dart';
import 'colors.dart';

/// Amenity code → glyph mapping for result-card affordances (§7.2: shown only
/// when the amenity is present on the property, never greyed out).
IconData? amenityGlyph(String code) {
  switch (code) {
    case 'wifi':
      return Icons.wifi;
    case 'pool_shared':
    case 'pool_private':
      return Icons.pool;
    case 'gym':
      return Icons.fitness_center;
    case 'ac':
      return Icons.ac_unit;
    case 'security_24h':
      return Icons.shield;
    case 'power_24h':
      return Icons.bolt;
    default:
      return null;
  }
}

/// Editorial property card (guest discovery) + dense stat card (owner dashboard).
class PropertyCard extends StatelessWidget {
  final String title;
  final String neighborhood;
  final String priceLabel;
  final String? imageUrl;
  final bool isVideo;
  final List<String> amenityCodes;
  final double? rating;
  final int? reviewCount;
  final String bookingModeLabel;
  final VoidCallback? onTap;
  const PropertyCard({super.key, required this.title, required this.neighborhood, required this.priceLabel, this.imageUrl, this.isVideo = false, this.amenityCodes = const [], this.rating, this.reviewCount, this.bookingModeLabel = 'Instant Book', this.onTap});

  @override
  Widget build(BuildContext context) {
    final glyphs = [for (final c in amenityCodes) amenityGlyph(c)].whereType<IconData>().take(3).toList();
    return GestureDetector(
      onTap: onTap,
      child: Card(
        color: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: ShortlefyColors.bone)),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 16 / 10,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  imageUrl != null && !isVideo
                      ? Image.network(imageUrl!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(color: ShortlefyColors.bone))
                      : Container(color: ShortlefyColors.bone, child: const Icon(Icons.photo, color: Colors.white70, size: 40)),
                  // Reel thumbnail: play badge instead of a broken video frame (§7.2).
                  if (isVideo)
                    const Positioned(right: 10, bottom: 10, child: CircleAvatar(backgroundColor: Colors.black54, child: Icon(Icons.play_arrow, color: Colors.white))),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontFamily: 'Fraunces', fontSize: 18, fontWeight: FontWeight.w600)),
                  Text(neighborhood, style: const TextStyle(color: ShortlefyColors.bone, fontSize: 12)),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Text(priceLabel, style: const TextStyle(fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()])),
                      const Spacer(),
                      for (final g in glyphs) Padding(padding: const EdgeInsets.only(left: 6), child: Icon(g, size: 16, color: ShortlefyColors.maroon)),
                      if (rating != null) Padding(padding: const EdgeInsets.only(left: 6), child: Text('★ ${rating!.toStringAsFixed(1)} (${reviewCount ?? 0})')),
                    ],
                  ),
                  const SizedBox(height: 6),
                  _Badge(bookingModeLabel),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  final String label;
  const _Badge(this.label);
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: ShortlefyColors.champagneGold.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(999)),
      child: Text(label, style: const TextStyle(color: ShortlefyColors.deepGold, fontSize: 11, fontWeight: FontWeight.w600)),
    );
  }
}

/// Verification badge — navy (trust), visually distinct from maroon brand (palette rule).
class VerifiedBadge extends StatelessWidget {
  const VerifiedBadge({super.key});
  @override
  Widget build(BuildContext context) {
    return const Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(Icons.verified, color: ShortlefyColors.navy, size: 16),
      SizedBox(width: 4),
      Text('Verified', style: TextStyle(color: ShortlefyColors.navy, fontSize: 12, fontWeight: FontWeight.w600)),
    ]);
  }
}
