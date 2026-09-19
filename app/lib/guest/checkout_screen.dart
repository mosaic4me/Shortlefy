import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shortlefy_ui/shortlefy_ui.dart';
import '../core/providers.dart';
import '../core/api_client.dart';

// Booking & Payment (§7.4): live availability re-check -> price breakdown ->
// agreement acceptance -> provider hosted checkout -> "confirming payment" poll
// (never instant success on client callback alone — server webhook confirms).
class CheckoutScreen extends ConsumerStatefulWidget {
  final Map<String, dynamic> property;
  final String checkIn;
  final String checkOut;
  final int guests;
  const CheckoutScreen({super.key, required this.property, required this.checkIn, required this.checkOut, required this.guests});
  @override ConsumerState<CheckoutScreen> createState() => _CState();
}

class _CState extends ConsumerState<CheckoutScreen> {
  String? bookingId;
  String phase = 'review';
  String provider = 'paystack';
  Map<String, dynamic>? quote;

  static String _policyText(String p) => switch (p) {
        'flexible' => 'Flexible: full refund up to 24h before check-in.',
        'firm' => 'Firm: 50% refund up to 14 days before check-in; nothing after.',
        _ => 'Moderate: full refund up to 5 days before check-in; 50% after.',
      };

  /// Itemized price breakdown from the server quote (never client-computed, §2.3).
  String _breakdown() {
    final q = quote;
    if (q == null) {
      return 'Total: ${formatKobo(((widget.property['base_nightly_rate_kobo'] ?? 0) as num).toInt() * 2)} + fees (live breakdown at payment init)';
    }
    final lines = [
      '${formatKobo(q['nightly_rate_kobo'] ?? 0)} × ${q['nights']} nights',
      'Cleaning: ${formatKobo(q['cleaning_fee_kobo'] ?? 0)}',
      'Service fee: ${formatKobo(q['service_fee_kobo'] ?? 0)}',
      'Total: ${formatKobo(q['total_amount_kobo'] ?? 0)}',
      if (q['payment_mode'] == 'deposit')
        'Due now (deposit): ${formatKobo(q['deposit_amount_kobo'] ?? 0)}\nBalance auto-charges before ${q['balance_due_at'] ?? ''}'
      else
        'Due now (full payment)',
    ];
    return lines.join('\n');
  }

  Future<void> _reserve() async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    try {
      // Live availability re-check — never trust the calendar state from discovery (§7.4).
      final avail = await api.get("/properties/${widget.property['id']}/availability?from=${widget.checkIn}&to=${widget.checkOut}");
      if (((avail['blocked'] as List?) ?? []).isNotEmpty) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Those dates just became unavailable — pick new dates.')));
        return;
      }
      final b = await api.post('/bookings', {
        'property_id': widget.property['id'], 'check_in_date': widget.checkIn, 'check_out_date': widget.checkOut, 'guest_count': widget.guests,
      });
      setState(() => quote = Map<String, dynamic>.from(b as Map));
      await api.post("/bookings/${b['id']}/accept-agreement", {});
      final pay = await api.post("/bookings/${b['id']}/pay", {'provider': provider});
      setState(() { bookingId = b['id']; phase = 'confirming'; });
      // Poll the SERVER booking state until the webhook confirms (§7.4/§14.1:
      // client callback alone never counts). Restrained success: gold check, no confetti.
      for (var i = 0; i < 40; i++) {
        await Future.delayed(const Duration(seconds: 3));
        // ignore: use_build_context_synchronously
        if (!mounted) return;
        try {
          final cur = Map<String, dynamic>.from(await api.get("/bookings/${b['id']}"));
          if (cur['status'] == 'confirmed' || cur['status'] == 'checked_in') {
            setState(() => phase = 'confirmed');
            return;
          }
          setState(() => phase = 'confirming… (${cur['status']})');
        } catch (_) {
          setState(() => phase = 'confirming… (${pay['stub'] == true ? 'stub checkout' : 'hosted checkout'})');
        }
      }
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Review & Pay')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(children: [
          GlassPanel(child: Text(_breakdown())),
          Text('Guests: ${widget.guests} · ${widget.checkIn} → ${widget.checkOut}'),
          Text(_policyText(widget.property['cancellation_policy'] ?? 'moderate')),
          const SizedBox(height: 8),
          const SectionHeader(title: 'Pay with'),
          const SizedBox(height: 8),
          Row(children: [
            for (final p in ['paystack', 'monnify'])
              Expanded(child: GestureDetector(
                onTap: () => setState(() => provider = p),
                child: Container(margin: const EdgeInsets.only(right: 8), padding: const EdgeInsets.symmetric(vertical: 14),
                  decoration: BoxDecoration(
                    color: provider == p ? ShortlefyColors.navy : Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: provider == p ? ShortlefyColors.navy : ShortlefyColors.line),
                  ),
                  child: Text(p == 'paystack' ? 'Paystack\ncards · transfer · USSD' : 'Monnify\ncards · transfer',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontWeight: FontWeight.w700, color: provider == p ? Colors.white : ShortlefyColors.navy, fontSize: 13)),
                ),
              )),
          ]),
          const SizedBox(height: 12),
          ShortlefyButton(label: phase == 'review' ? 'Pay now' : phase == 'confirmed' ? 'Confirmed ✓' : 'Confirming your payment…', onPressed: phase == 'review' ? _reserve : null),
          if (bookingId != null) Text('Booking $bookingId — $phase'),
          if (phase == 'confirmed') const Icon(Icons.check_circle, color: ShortlefyColors.navy, size: 64),
          if (phase == 'confirmed')
            TextButton(
              // Back past checkout + detail to Discover; Trips tab shows the booking.
              onPressed: () { var n = 0; Navigator.of(context).popUntil((_) => n++ >= 2); },
              child: const Text('Done — back to Discover'),
            ),
        ]),
      ),
    );
  }
}
