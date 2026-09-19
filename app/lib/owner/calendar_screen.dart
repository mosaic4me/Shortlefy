import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shortlefy_ui/shortlefy_ui.dart';
import '../core/providers.dart';

// Calendar on the unified standard: property picker (or portfolio ALL feed),
// server-authoritative blocked ranges, manual block/unblock, iCal import/export.
// Booked ranges are auto-derived (never manual, §8.4).
class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({super.key});
  @override ConsumerState<CalendarScreen> createState() => _CState();
}

class _CState extends ConsumerState<CalendarScreen> {
  String? propId;
  List<dynamic> myProps = [];
  List<dynamic> blocked = [];
  final fromCtl = TextEditingController(text: '2026-10-01');
  final toCtl = TextEditingController(text: '2026-11-01');
  final icsCtl = TextEditingController();

  @override
  void initState() { super.initState(); _loadProps(); }

  Future<void> _loadProps() async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    try { myProps = await api.post('/owners/properties', {}) as List? ?? []; } catch (_) { myProps = []; }
    setState(() {});
  }

  bool get _all => propId == null || propId == 'ALL';

  String? loadError;
  DateTime shownMonth = DateTime(DateTime.now().year, DateTime.now().month, 1);

  static DateTime? _day(dynamic v) {
    try {
      final s = '$v';
      if (s.length < 10) return null;
      return DateTime.parse(s.substring(0, 10));
    } catch (_) { return null; }
  }

  static String _key(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Day marks for the grid: date-key → 'booking' | 'block'. Bookings use [)
  /// checkout-free semantics; manual blocks are end-inclusive. Booking wins on
  /// overlap (money first).
  Map<String, String> _dayMarks() {
    final m = <String, String>{};
    for (final b in blocked) {
      final s = _day(b['s']);
      final e = _day(b['e']);
      if (s == null || e == null) continue;
      final isBooking = '${b['kind'] ?? ''}'.startsWith('booking');
      var d = s;
      while (!d.isAfter(isBooking ? e.subtract(const Duration(days: 1)) : e)) {
        final k = _key(d);
        if (m[k] != 'booking') m[k] = isBooking ? 'booking' : 'block';
        d = d.add(const Duration(days: 1));
        if (d.difference(s).inDays > 370) break;
      }
    }
    return m;
  }

  List<dynamic> _entriesOn(DateTime day) {
    final k = _key(day);
    return blocked.where((b) {
      final s = _day(b['s']);
      final e = _day(b['e']);
      if (s == null || e == null) return false;
      final isBooking = '${b['kind'] ?? ''}'.startsWith('booking');
      final last = isBooking ? e.subtract(const Duration(days: 1)) : e;
      return !day.isBefore(s) && !day.isAfter(last) && _key(day) == k;
    }).toList();
  }

  Future<void> _load() async {
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    try {
      if (_all) {
      final r = await api.get('/bookings/owner/calendar?from=${fromCtl.text}&to=${toCtl.text}');
      if (!mounted) return;
      setState(() {
        blocked = [...(r['bookings'] as List? ?? []).map((b) => {'s': b['check_in_date'], 'e': b['check_out_date'], 'kind': 'booking:${b['status']}', 'title': b['title']}), ...(r['blocks'] as List? ?? []).map((b) => {'s': b['start_date'], 'e': b['end_date'], 'kind': 'block', 'id': b['id'], 'title': b['title']})];
        loadError = null;
      });
      return;
    }
    final r = await api.get('/properties/$propId/availability?from=${fromCtl.text}&to=${toCtl.text}');
      if (!mounted) return;
      setState(() {
        blocked = (r['blocked'] as List? ?? []);
        loadError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => loadError = 'Couldn’t load calendar. Check connection and retry.');
    }
  }

  Future<void> _block() async {
    if (_all) return;
    final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
    await api.post('/properties/$propId/blocks', {'start_date': fromCtl.text, 'end_date': toCtl.text});
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ShortlefyColors.canvas,
      appBar: AppBar(title: Text('Calendar', style: ShortlefyType.headline(context, size: 20))),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 110), children: [
        DropdownButton<String>(
          value: propId,
          hint: const Text('Property (or portfolio)'),
          items: [const DropdownMenuItem(value: 'ALL', child: Text('ALL properties')), for (final p in myProps) DropdownMenuItem(value: p['id'] as String, child: Text(p['title'] ?? ''))],
          onChanged: (v) => setState(() => propId = v),
        ),
        Row(children: [Expanded(child: TextField(controller: fromCtl, decoration: const InputDecoration(labelText: 'From'))), Expanded(child: TextField(controller: toCtl, decoration: const InputDecoration(labelText: 'To')))]),
        Row(children: [ShortlefyButton(label: 'Load', onPressed: _load, primary: false), const SizedBox(width: 8), ShortlefyButton(label: 'Block dates', onPressed: _all ? null : _block)]),
        const SizedBox(height: 10),
        _MonthGrid(
          month: shownMonth,
          marks: _dayMarks(),
          onPrev: () => setState(() => shownMonth = DateTime(shownMonth.year, shownMonth.month - 1, 1)),
          onNext: () => setState(() => shownMonth = DateTime(shownMonth.year, shownMonth.month + 1, 1)),
          onDay: (day) {
            final entries = _entriesOn(day);
            showDialog(context: context, builder: (ctx) => AlertDialog(
              title: Text(_key(day)),
              content: entries.isEmpty
                  ? const Text('Available — no bookings or blocks cover this day.')
                  : Column(mainAxisSize: MainAxisSize.min, children: [
                      for (final e in entries)
                        ListTile(dense: true,
                          leading: Icon(Icons.circle, size: 12,
                            color: '${e['kind'] ?? ''}'.startsWith('booking') ? ShortlefyColors.navy : ShortlefyColors.maroon),
                          title: Text('${e['title'] ?? e['kind'] ?? ''}'),
                          subtitle: Text('${e['s']} → ${e['e']}')),
                    ]),
              actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
            ));
          },
        ),
        const SizedBox(height: 6),
        Row(children: const [
          Icon(Icons.circle, size: 10, color: ShortlefyColors.navy),
          Text(' booked  ', style: TextStyle(fontSize: 12, color: Colors.grey)),
          Icon(Icons.circle, size: 10, color: ShortlefyColors.maroon),
          Text(' blocked', style: TextStyle(fontSize: 12, color: Colors.grey)),
        ]),
        if (!_all && propId != null)
          SelectableText('iCal feed: ${(ref.read(apiProvider)).baseUrl}/properties/$propId/calendar.ics',
            style: const TextStyle(fontSize: 12, color: Colors.grey)),
        if (!_all) ...[
          Row(children: [Expanded(child: TextField(controller: icsCtl, decoration: const InputDecoration(hintText: 'Paste external iCal feed to import blocks'))),
            IconButton(icon: const Icon(Icons.download), onPressed: () async {
              final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
              try {
                final r = await api.post('/properties/$propId/calendar-import', {'ics': icsCtl.text});
                if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Imported ${r['imported']} ranges.')));
                _load();
              } catch (e) { if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'))); }
            })]),
        ],
        const SizedBox(height: 8),
        if (loadError != null)
          Container(padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
            child: Text(loadError!, style: const TextStyle(color: ShortlefyColors.maroon))),
        for (final b in blocked)
          Card(child: ListTile(title: Text('${b['s']} → ${b['e']} (${b['kind'] ?? ''})${b['title'] != null ? ' · ${b['title']}' : ''}'),
            trailing: (b['kind'] == 'block' && b['id'] != null) ? IconButton(icon: const Icon(Icons.delete), onPressed: () async {
              final api = ref.read(apiProvider)..token = ref.read(sessionProvider);
              await api.post('/properties/blocks/${b['id']}/delete', {});
              _load();
            }) : null)),
      ]));
  }
}

/// Visual month grid (pure Flutter, no extra deps): booked days navy,
/// manually blocked days maroon, today ringed. Tap a day for its entries.
class _MonthGrid extends StatelessWidget {
  final DateTime month;
  final Map<String, String> marks;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final ValueChanged<DateTime> onDay;
  const _MonthGrid({required this.month, required this.marks, required this.onPrev, required this.onNext, required this.onDay});

  static const _months = ['January','February','March','April','May','June','July','August','September','October','November','December'];

  static bool _isToday(DateTime d) {
    final t = DateTime.now();
    return d.year == t.year && d.month == t.month && d.day == t.day;
  }

  @override
  Widget build(BuildContext context) {
    final first = DateTime(month.year, month.month, 1);
    final lead = (first.weekday - 1) % 7;
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
      child: Column(children: [
        Row(children: [
          IconButton(icon: const Icon(Icons.chevron_left, color: ShortlefyColors.navy), onPressed: onPrev),
          Expanded(child: Text('${_months[month.month - 1]} ${month.year}',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: ShortlefyColors.navy))),
          IconButton(icon: const Icon(Icons.chevron_right, color: ShortlefyColors.navy), onPressed: onNext),
        ]),
        const SizedBox(height: 4),
        Row(children: [
          for (final w in ['Mo','Tu','We','Th','Fr','Sa','Su'])
            Expanded(child: Text(w, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, color: Colors.grey, fontWeight: FontWeight.w600))),
        ]),
        const SizedBox(height: 4),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 7),
          itemCount: lead + daysInMonth,
          itemBuilder: (_, i) {
            if (i < lead) return const SizedBox.shrink();
            final day = DateTime(month.year, month.month, i - lead + 1);
            final mark = marks[_CState._key(day)];
            final booked = mark == 'booking';
            final blockedDay = mark == 'block';
            return GestureDetector(
              onTap: () => onDay(day),
              child: Container(
                margin: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: booked ? ShortlefyColors.navy : blockedDay ? ShortlefyColors.maroon : Colors.transparent,
                  border: _isToday(day) && !booked && !blockedDay
                      ? Border.all(color: ShortlefyColors.maroon, width: 1.5)
                      : null,
                ),
                alignment: Alignment.center,
                child: Text('${day.day}',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600,
                        color: (booked || blockedDay) ? Colors.white : ShortlefyColors.navy)),
              ),
            );
          },
        ),
      ]),
    );
  }
}
