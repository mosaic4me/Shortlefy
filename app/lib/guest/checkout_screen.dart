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
  String? identityStatus;

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      try {
        final me = await (ref.read(apiProvider)..token = ref.read(sessionProvider)).get('/account/me');
        if (mounted) setState(() => identityStatus = '${me['identity_status'] ?? ''}');
      } catch (_) {}
    });
  }

  static String _policyText(String p) => switch (p) {
        'flexible' => 'Flexible: full refund up to 24h before check-in.',
        'firm' => 'Firm: 50% refund up to 14 days before check-in; nothing after.',
        _ => 'Moderate: full refund up to 5 days before check-in; 50% after.',
      };

  /// Itemized price breakdown from the server quote (never client-computed, §2.3).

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
    final photo = widget.property['cover_url'] ?? widget.property['first_photo'];
    return Scaffold(
      backgroundColor: ShortlefyColors.canvas,
      appBar: AppBar(title: const Text('Review & Pay')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 30),
        children: [
          // Stay header: photo + title + area + rating.
          Container(height: 170,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              color: ShortlefyColors.bone,
              image: photo != null ? DecorationImage(image: NetworkImage(photo), fit: BoxFit.cover,
                  colorFilter: ColorFilter.mode(Colors.black.withValues(alpha: 0.30), BlendMode.darken)) : null,
            ),
            padding: const EdgeInsets.all(16),
            child: Column(mainAxisAlignment: MainAxisAlignment.end, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(widget.property['title'] ?? '', maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800)),
              Text('${widget.property['neighborhood'] ?? ''}, ${widget.property['city'] ?? ''}',
                  style: const TextStyle(color: Colors.white70, fontSize: 13)),
            ]),
          ),
          const SizedBox(height: 12),
          // Stay summary card: dates + guests + policy.
          Container(padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
            child: Column(children: [
              _sumRow(Icons.calendar_month_outlined, 'Dates', '${widget.checkIn} → ${widget.checkOut}'),
              _sumRow(Icons.people_outline, 'Guests', '${widget.guests}'),
              _sumRow(Icons.policy_outlined, 'Cancellation', _policyText(widget.property['cancellation_policy'] ?? 'moderate')),
            ])),
          const SizedBox(height: 12),
          // KYC gate notice: payment-init requires verified identity.
          if (identityStatus != null && identityStatus != 'verified')
            Container(padding: const EdgeInsets.all(14), margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(color: ShortlefyColors.maroon.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(16)),
              child: const Row(children: [
                Icon(Icons.verified_user_outlined, color: ShortlefyColors.maroon),
                SizedBox(width: 8),
                Expanded(child: Text('Verify your NIN/BVN in Profile before paying — identity check runs at payment.',
                    style: TextStyle(fontSize: 13, color: ShortlefyColors.maroon))),
              ])),
          const SectionHeader(title: 'Price breakdown'),
          const SizedBox(height: 8),
          Container(padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
            child: Column(children: _breakdownRows())),
          const SizedBox(height: 12),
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
          if (bookingId != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text('Booking $bookingId — $phase', style: const TextStyle(color: Colors.grey, fontSize: 12))),
          if (phase == 'confirmed') Padding(padding: const EdgeInsets.only(top: 12), child: Icon(Icons.check_circle, color: ShortlefyColors.navy, size: 64)),
          if (phase == 'confirmed')
            TextButton(
              // Back past checkout + detail to Discover; Trips tab shows the booking.
              onPressed: () { var n = 0; Navigator.of(context).popUntil((_) => n++ >= 2); },
              child: const Text('Done — back to Discover'),
            ),
        ],
      ),
    );
  }

  Widget _sumRow(IconData icon, String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(children: [
      Icon(icon, size: 18, color: ShortlefyColors.navy),
      const SizedBox(width: 8),
      Text(label, style: const TextStyle(fontSize: 13, color: Colors.grey)),
      const Spacer(),
      Flexible(child: Text(value, textAlign: TextAlign.end, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ShortlefyColors.ink))),
    ]),
  );

  /// Itemized price rows from the server quote (never client-computed, §2.3).
  List<Widget> _breakdownRows() {
    Widget row(String label, dynamic kobo, {bool total = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(children: [
        Text(label, style: TextStyle(fontSize: 13, color: total ? ShortlefyColors.ink : Colors.grey, fontWeight: total ? FontWeight.w700 : FontWeight.w400)),
        const Spacer(),
        Text(_ck(kobo), style: TextStyle(fontSize: total ? 16 : 13, fontWeight: FontWeight.w800, color: ShortlefyColors.ink,
            fontFeatures: const [FontFeature.tabularFigures()])),
      ]),
    );
    final q = quote;
    if (q == null) {
      return [
        row('Nightly estimate', ((widget.property['base_nightly_rate_kobo'] ?? 0) as num).toInt() * 2),
        const Text('Live itemized breakdown appears at payment init.', style: TextStyle(fontSize: 12, color: Colors.grey)),
      ];
    }
    return [
      row('${_ck(q['nightly_rate_kobo'])} × ${q['nights']} nights', (q['nightly_rate_kobo'] ?? 0)),
      row('Cleaning fee', q['cleaning_fee_kobo']),
      row('Service fee', q['service_fee_kobo']),
      const Divider(),
      row('Total', q['total_amount_kobo'], total: true),
      if (q['payment_mode'] == 'deposit') ...[
        row('Due now (deposit)', q['deposit_amount_kobo'], total: true),
        Text('Balance auto-charges before ${q['balance_due_at'] ?? ''}.', style: const TextStyle(fontSize: 12, color: Colors.grey)),
      ] else
        const Text('Due now (full payment).', style: TextStyle(fontSize: 12, color: Colors.grey)),
    ];
  }

  static String _ck(dynamic v) => formatKobo(((v ?? 0) as num).toInt());
}
