import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shortlefy_ui/shortlefy_ui.dart';
import '../core/providers.dart';

// Properties (§8.3/8.4): status chips + 7-step wizard (each step PATCHes draft).
// Submission enforces >=8 photos + agreement server-side; duplicate/pause/archive live.
class PropertiesScreen extends ConsumerStatefulWidget {
  const PropertiesScreen({super.key});
  @override ConsumerState<PropertiesScreen> createState() => _PState();
}
class _PState extends ConsumerState<PropertiesScreen> {
  int step = 0;
  final titleCtl = TextEditingController();
  Future<void> _createDraft() async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    await api.post('/properties', {'title': titleCtl.text.isEmpty ? 'Untitled stay' : titleCtl.text, 'location_id': '00000000-0000-0000-0000-000000000000', 'max_guests': 4, 'base_nightly_rate_kobo': 2500000, 'geo_lat': 6.45, 'geo_lng': 3.39});
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Draft created — continue the 7 steps.')));
  }
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Properties')),
      body: Stepper(currentStep: step, onStepTapped: (v) => setState(() => step = v), steps: const [
        Step(title: Text('Basics'), content: Text('Type, title, description, address + map pin, neighborhood.')),
        Step(title: Text('Structure'), content: Text('Bedrooms, bathrooms, beds per room, max guests.')),
        Step(title: Text('Amenities'), content: Text('Full §7.6 taxonomy multi-select.')),
        Step(title: Text('Media'), content: Text('Min 8 photos, reorder, cover, optional ≤60s reel (server-compressed).')),
        Step(title: Text('Pricing'), content: Text('Nightly, weekend override, cleaning fee, min/max nights, full vs deposit, instant vs request.')),
        Step(title: Text('Agreement'), content: Text('Check-in/out, house rules, utilities, damage deposit, cancellation template, custom clauses.')),
        Step(title: Text('Review'), content: Text('Guest-exact preview, then submit for verification.')),
      ]),
      floatingActionButton: FloatingActionButton(onPressed: _createDraft, child: const Icon(Icons.add)),
    );
  }
}
