import 'package:flutter/material.dart';
import 'colors.dart';

/// Editorial property card (guest discovery) + dense stat card (owner dashboard).
class PropertyCard extends StatelessWidget {
  final String title;
  final String neighborhood;
  final String priceLabel;
  final String? imageUrl;
  final double? rating;
  final int? reviewCount;
  final String bookingModeLabel;
  final VoidCallback? onTap;
  const PropertyCard({super.key, required this.title, required this.neighborhood, required this.priceLabel, this.imageUrl, this.rating, this.reviewCount, this.bookingModeLabel = 'Instant Book', this.onTap});

  @override
  Widget build(BuildContext context) {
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
              child: imageUrl != null
                  ? Image.network(imageUrl!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(color: ShortlefyColors.bone))
                  : Container(color: ShortlefyColors.bone),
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
                      if (rating != null) Text('★ ${rating!.toStringAsFixed(1)} (${reviewCount ?? 0})'),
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

/// Verification badge — always green, never gold (§9.1).
class VerifiedBadge extends StatelessWidget {
  const VerifiedBadge({super.key});
  @override
  Widget build(BuildContext context) {
    return const Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(Icons.verified, color: ShortlefyColors.verifiedGreen, size: 16),
      SizedBox(width: 4),
      Text('Verified', style: TextStyle(color: ShortlefyColors.verifiedGreen, fontSize: 12, fontWeight: FontWeight.w600)),
    ]);
  }
}
