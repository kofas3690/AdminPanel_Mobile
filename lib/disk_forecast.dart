import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'container_history_view.dart' show HistoryPainter;
import 'containers.dart' show HistoryPoint;
import 'models.dart';
import 'ui.dart';

/// When the main disk would be full at last week's rate (panel 7.9.90, contract section 21; app 0.76.11), on the Free
/// space screen: one sentence and the week as a small chart, before there is any alert (7.9.81 alerts at 3 days).

class DiskForecast {
  final String state; // filling, steady, shrinking, early
  final String text;
  final double? percent, daysLeft;
  final int? perDay, fullAt;
  final List<HistoryPoint> points; // mem holds the percent (HistoryPainter draws one key)
  const DiskForecast({required this.state, required this.text, this.percent, this.daysLeft, this.perDay, this.fullAt, this.points = const []});

  static DiskForecast? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['state'] is! String || d['text'] is! String) return null;
    double? n(Object? v) => v is num ? v.toDouble() : null;
    final pts = <HistoryPoint>[];
    if (d['points'] is List) {
      for (final p in d['points'] as List) {
        if (p is List && p.length == 2 && p[0] is int && p[1] is num) pts.add(HistoryPoint(p[0] as int, mem: (p[1] as num).toDouble()));
      }
    }
    return DiskForecast(state: d['state'] as String, text: d['text'] as String, percent: n(d['percent']), daysLeft: n(d['days_left']),
        perDay: d['per_day'] is int ? d['per_day'] as int : null, fullAt: d['full_at'] is int ? d['full_at'] as int : null, points: pts);
  }

  bool get filling => state == 'filling';
  bool get soon => filling && (daysLeft ?? 999) < 14;

  /// "around Tue 5 Jan", when filling
  String? get when => fullAt == null ? null : 'around ${formatWhen(DateTime.fromMillisecondsSinceEpoch(fullAt! * 1000)).split(',').first}';

  /// Runs of readings; a gap of over 3 hours (the panel was stopped) breaks the line.
  List<List<HistoryPoint>> get segments {
    final out = <List<HistoryPoint>>[];
    List<HistoryPoint>? cur;
    for (final p in points) {
      if (cur == null || p.t - cur.last.t > 3 * 3600) { cur = [p]; out.add(cur); } else { cur.add(p); }
    }
    return out;
  }
}

class DiskForecastCard extends StatelessWidget {
  final DiskForecast forecast;
  const DiskForecastCard({super.key, required this.forecast});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final f = forecast;
    final tone = f.soon ? c.warn : f.filling ? c.ink : c.ok;
    return Padding(padding: const EdgeInsets.only(bottom: 12), child: Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Icon(f.filling ? Icons.trending_up_rounded : f.state == 'shrinking' ? Icons.trending_down_rounded : Icons.trending_flat_rounded, color: tone, size: 20),
        const SizedBox(width: 8),
        Expanded(child: Text(f.filling && f.daysLeft != null ? 'Full in about ${_days(f.daysLeft!)}' : f.state == 'early' ? 'Where it is heading' : f.state == 'shrinking' ? 'Emptying' : 'Not filling up',
            style: TextStyle(color: tone, fontSize: 16, fontWeight: FontWeight.w800))),
        if (f.when != null) Text(f.when!, style: TextStyle(color: c.muted, fontSize: 12.5)),
      ]),
      const SizedBox(height: 6),
      Text(f.text, style: TextStyle(color: c.muted, fontSize: 13)),
      if (f.points.length >= 2) ...[
        const SizedBox(height: 10),
        SizedBox(height: 96, width: double.infinity, child: CustomPaint(painter: HistoryPainter(
          segments: [f.segments], keys: const ['mem'], colors: [f.soon ? c.warn : c.brand], yMax: 100, line: 100,
          tMin: f.points.first.t, tMax: f.points.last.t, grid: c.border, text: c.muted, lineColor: c.bad, label: (v) => '${v.round()}%'))),
        const SizedBox(height: 4),
        Text('The last week. The dashed line is full.', style: TextStyle(color: c.muted, fontSize: 12)),
      ],
    ])));
  }

  static String _days(double d) => d < 1.5 ? '${(d * 24).round().clamp(1, 36)} hours' : d < 60 ? '${d.round()} days' : '${(d / 30.4).round()} months';
}

/// Loads the forecast for the Free space screen; shows nothing when the panel cannot say (older panels).
class DiskForecastLoader extends StatefulWidget {
  final PanelClient client;
  final DiskForecast? initial; // tests
  const DiskForecastLoader({super.key, required this.client, this.initial});
  @override
  State<DiskForecastLoader> createState() => _DiskForecastLoaderState();
}

class _DiskForecastLoaderState extends State<DiskForecastLoader> {
  DiskForecast? f;

  @override
  void initState() {
    super.initState();
    f = widget.initial;
    if (f == null) _load();
  }

  Future<void> _load() async {
    try {
      final x = await widget.client.diskForecast();
      if (mounted) setState(() => f = x);
    } catch (_) {} // the rest of the screen works without it
  }

  @override
  Widget build(BuildContext context) => f == null ? const SizedBox.shrink() : DiskForecastCard(forecast: f!);
}
