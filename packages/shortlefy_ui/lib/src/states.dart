import 'package:flutter/material.dart';
import 'colors.dart';

// Shared empty + status components for the unification pass: every list screen
// gets a designed empty state (never a blank page, never mocked content) and a
// consistent status pill (booking, verification, payment, dispute states).
class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  const EmptyState({super.key, required this.icon, required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 24),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
      child: Column(children: [
        Container(width: 56, height: 56,
          decoration: BoxDecoration(shape: BoxShape.circle, color: ShortlefyColors.maroon.withValues(alpha: 0.10)),
          child: Icon(icon, color: ShortlefyColors.maroon, size: 28)),
        const SizedBox(height: 12),
        Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: ShortlefyColors.navy)),
        const SizedBox(height: 4),
        Text(subtitle, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: Colors.grey)),
      ]),
    );
  }
}

/// Status pill: one visual language for every state in guest, owner, admin.
class StatusPill extends StatelessWidget {
  final String status;
  const StatusPill({super.key, required this.status});

  static Color _color(String s) {
    switch (s) {
      case 'confirmed':
      case 'checked_in':
      case 'completed':
      case 'active':
      case 'approved':
      case 'success':
      case 'available':
        return ShortlefyColors.navy;
      case 'reserved_unpaid':
      case 'pending_payment_confirmation':
      case 'pending':
      case 'pending_review':
      case 'open':
        return ShortlefyColors.maroon;
      case 'cancelled_by_guest':
      case 'cancelled_by_owner':
      case 'expired':
      case 'failed':
      case 'rejected':
        return Colors.grey;
      case 'disputed':
      case 'under_review':
      case 'held':
      case 'escalated':
        return ShortlefyColors.alertTerracotta;
      default:
        return Colors.grey;
    }
  }

  static String _label(String s) => s.replaceAll('_', ' ');

  @override
  Widget build(BuildContext context) {
    final c = _color(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(999)),
      child: Text(_label(status), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: c)),
    );
  }
}
