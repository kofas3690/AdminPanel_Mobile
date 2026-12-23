import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'container_history_view.dart' show HistoryPainter;
import 'containers.dart' show HistoryPoint, bytesWords;
import 'ui.dart';

/// Each service's own memory on the Services screen (panel 7.9.88, app 0.76.5): the panel reads it every 10 minutes
/// (services of 32 MB and up) and says when one keeps growing, as with a leak (7.9.87's alerts).

class ServiceMemory {
  final String unit;
  final int bytes;
  final double share; // of the server's memory, 0 to 1
  final bool growing;
  const ServiceMemory({required this.unit, required this.bytes, this.share = 0, this.growing = false});

  /// Worth a second look: a quarter of the memory or more, or growing.
  bool get notable => growing || share >= 0.25;

  /// "1.2 GB (15%)", "1.2 GB (15%), growing"
  String get words => '${bytesWords(bytes)} (${(share * 100).round()}%)${growing ? ', growing' : ''}';

  static ServiceMemory? tryParse(Object? j) {
    if (j is! Map || j['unit'] is! String || j['bytes'] is! int) return null;
    final s = j['share'];
    return ServiceMemory(unit: j['unit'] as String, bytes: j['bytes'] as int, share: s is num ? s.toDouble() : 0, growing: j['growing'] == true);
  }

  /// GET /api/units/memory: {total, every, services: [...]}, by service name.
  static Map<String, ServiceMemory> listFrom(Object? d) {
    if (d is! Map || d['services'] is! List) return const {};
    return {for (final x in (d['services'] as List).map(tryParse).whereType<ServiceMemory>()) x.unit: x};
  }
}

class ServiceMemoryHistory {
  final String unit;
  final int total, every;
  final List<HistoryPoint> points; // mem: bytes
  final bool growing;
  final int? first, last; // the rise, when growing
  const ServiceMemoryHistory({required this.unit, this.total = 0, this.every = 600, this.points = const [], this.growing = false, this.first, this.last});

  static ServiceMemoryHistory? tryParse(Object? d) {
    if (d is! Map || d['unit'] is! String) return null;
    final pts = <HistoryPoint>[];
    if (d['points'] is List) {
      for (final p in d['points'] as List) {
        if (p is List && p.length == 2 && p[0] is int && p[1] is num) pts.add(HistoryPoint(p[0] as int, mem: (p[1] as num).toDouble()));
      }
    }
    int? n(Object? v) => v is int ? v : null;
    return ServiceMemoryHistory(unit: d['unit'] as String, total: n(d['total']) ?? 0, every: n(d['every']) ?? 600, points: pts,
        growing: d['growing'] == true, first: n(d['first']), last: n(d['last']));
  }

  /// Runs of readings; a gap (the service or the panel was stopped) breaks the line.
  List<List<HistoryPoint>> get segments {
    final out = <List<HistoryPoint>>[];
    List<HistoryPoint>? cur;
    for (final p in points) {
      if (cur == null || p.t - cur.last.t > 3 * every) { cur = [p]; out.add(cur); } else { cur.add(p); }
    }
    return out;
  }

  String get summary {
    if (points.isEmpty) return '';
    final now = points.last.mem!.round();
    final pct = total > 0 ? ' (${(now / total * 100).round()}% of the memory)' : '';
    return 'Now ${bytesWords(now)}$pct.${growing && first != null && last != null ? ' Growing: ${bytesWords(first!)} to ${bytesWords(last!)} in the last day, as with a leak.' : ''}';
  }
}

/// In a service's sheet: its memory over the last 24 hours.
class ServiceMemoryCard extends StatefulWidget {
  final PanelClient client;
  final String unit;
  final ServiceMemoryHistory? initial; // tests
  const ServiceMemoryCard({super.key, required this.client, required this.unit, this.initial});
  @override
  State<ServiceMemoryCard> createState() => _ServiceMemoryCardState();
}

class _ServiceMemoryCardState extends State<ServiceMemoryCard> {
  ServiceMemoryHistory? h;
  bool done = false;

  @override
  void initState() {
    super.initState();
    h = widget.initial;
    if (h == null) {
      _load();
    } else {
      done = true;
    }
  }

  Future<void> _load() async {
    try {
      final x = await widget.client.serviceMemoryHistory(widget.unit);
      if (mounted) setState(() { h = x; done = true; });
    } catch (_) {
      if (mounted) setState(() => done = true); // nothing shown: an older panel, or no readings
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final d = h;
    if (!done || d == null || d.points.isEmpty) return const SizedBox.shrink();
    final peak = d.points.map((p) => p.mem!).reduce(math.max);
    final warn = d.growing || (d.total > 0 && d.points.last.mem! / d.total >= 0.25);
    return Padding(padding: const EdgeInsets.only(top: 4), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SectionTitle('Memory, last 24 hours'),
      Panel(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(d.summary, style: TextStyle(color: warn ? c.warn : c.ink, fontSize: 13.5, fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        SizedBox(height: 110, width: double.infinity, child: CustomPaint(painter: HistoryPainter(
          segments: [d.segments], keys: const ['mem'], colors: [warn ? c.warn : c.brand], yMax: math.max(peak * 1.15, 1024.0 * 1024),
          tMin: math.min(d.points.first.t, d.points.last.t - 86400 + 1), tMax: d.points.last.t,
          grid: c.border, text: c.muted, lineColor: c.bad, label: (v) => bytesWords(v.round())))),
        const SizedBox(height: 6),
        Text('Its own memory, read every 10 minutes. Restarting it frees memory it holds by mistake.', style: TextStyle(color: c.muted, fontSize: 12)),
      ])),
    ]));
  }
}
