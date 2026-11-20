import 'dart:async';
import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'history.dart';
import 'models.dart';
import 'ui.dart';

int _nowSec() => DateTime.now().millisecondsSinceEpoch ~/ 1000;

/// CPU, memory, disk, load and temperature over 1 h, 6 h, 24 h or 7 d, drawn from what the panel recorded.
/// Rules this screen keeps: it never implies fresh data when the panel is unreachable (saved data is labelled with
/// its age and the chart greys out after the last real reading), a missing reading is "unavailable" rather than 0,
/// and gaps in the recording stay gaps.
class PerformancePage extends StatefulWidget {
  final PanelClient client;
  final String serverId, serverName;
  final HistoryCache cache;
  final Future<void> Function() onRevoked; // the panel said 401
  final String? initialMetric; // from an alert such as "Disk 91%"
  const PerformancePage({super.key, required this.client, required this.serverId, required this.serverName, required this.cache, required this.onRevoked, this.initialMetric});
  @override
  State<PerformancePage> createState() => _PerformancePageState();
}

class _PerformancePageState extends State<PerformancePage> {
  String range = '24h';
  late String metric = metricFromLink(widget.initialMetric);
  MetricsHistory? h;
  int? savedAt; // set when what is on screen is the saved copy, not a live answer
  int? fetchedAt; // phone clock when the live answer arrived
  String? error;
  bool loading = true;
  int? selected; // chosen time (panel clock), shared by all charts
  Timer? timer;
  int seq = 0; // only the newest request may change the screen

  @override
  void initState() {
    super.initState();
    _load();
    timer = Timer.periodic(const Duration(seconds: 60), (_) => _load(quiet: true));
  }

  @override
  void dispose() { timer?.cancel(); seq++; super.dispose(); }

  Future<void> _load({bool quiet = false}) async {
    final my = ++seq, r = range;
    if (!quiet && mounted) setState(() => loading = true);
    if (h == null) {
      final c = await widget.cache.load(widget.serverId, r); // something to look at while the panel answers, labelled as saved
      if (!mounted || my != seq) return;
      if (c != null && h == null) setState(() { h = c.history; savedAt = c.savedAt; });
    }
    try {
      final raw = await widget.client.metricsHistory(r);
      final parsed = MetricsHistory.tryParse(raw);
      if (parsed == null) throw const ApiError(0, 'The panel sent a history this app does not understand.');
      await widget.cache.save(widget.serverId, r, raw);
      if (!mounted || my != seq) return;
      setState(() { h = parsed; savedAt = null; fetchedAt = _nowSec(); error = null; loading = false; });
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (!mounted || my != seq) return;
      setState(() { error = e.status == 404 ? 'This panel does not have performance history yet (it needs AdminPanel 6.6.0 or newer).' : e.message; loading = false; });
    } catch (_) {
      if (!mounted || my != seq) return;
      setState(() { error = 'Could not load the history. Try again.'; loading = false; });
    }
  }

  void _setRange(String r) {
    if (r == range) return;
    seq++;
    setState(() { range = r; h = null; savedAt = null; fetchedAt = null; error = null; selected = null; loading = true; });
    _load();
  }

  Color _color(String k) => switch (k) {
        'cpu' => context.c.brand, 'mem' => context.c.ok, 'disk' => const Color(0xFF0891B2), 'load' => const Color(0xFF7C3AED), _ => const Color(0xFFDB2777),
      };

  Color _levelColor(String? lv, Color normal) => lv == 'critical' ? context.c.bad : lv == 'warning' ? context.c.warn : normal;

  /// Seconds the data on screen is older than "now" because the panel could not be reached (0 when live and fresh).
  int get _behind {
    final now = _nowSec();
    if (savedAt != null) return math.max(0, now - savedAt!);
    if (error != null && fetchedAt != null) return math.max(0, now - fetchedAt!);
    return 0;
  }

  Widget _banner() {
    final d = h;
    final age = _behind;
    if (savedAt != null || (error != null && d != null)) {
      final when = formatAge(age);
      return Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(
        '${error ?? 'Waiting for the panel.'}  Showing saved data from $when. The chart is greyed after the last real reading.', color: context.c.warn));
    }
    if (error != null) return Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(error!));
    if (d != null && d.collectorStale) {
      return Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(
        d.lastSampleAt == null
            ? 'The panel has not recorded anything yet.'
            : 'The panel has not recorded a reading for a while (last one ${formatAge(math.max(0, d.serverNow > 0 ? d.serverNow - d.lastSampleAt! : 0))}). Newer values may be missing.',
        color: context.c.warn));
    }
    return const SizedBox.shrink();
  }

  Widget _card(String k, MetricsHistory d) {
    final title = metricTitles[k]!;
    final color = _color(k);
    final stat = d.summary[k];
    if (stat == null || !(d.available[k] ?? false)) {
      return Padding(padding: const EdgeInsets.only(bottom: 12), child: Panel(child: Row(children: [
        IconBadge(Icons.info_outline_rounded, context.c.muted, size: 36),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: TextStyle(color: context.c.ink, fontWeight: FontWeight.w700, fontSize: 15)),
          Text(k == 'temp' ? 'Unavailable on this server (no temperature sensor reported).' : 'Not recorded for this range.', style: TextStyle(color: context.c.muted, fontSize: 12.5)),
        ])),
      ])));
    }
    final th = d.thresholds[k];
    final sel = selected == null ? null : d.points.where((p) => p.t == selected).cast<MetricPoint?>().firstWhere((_) => true, orElse: () => null);
    final selV = sel?[k];
    final growth = k == 'disk' ? d.perDay('disk') : null;
    final peakLv = d.level(k, stat.max);
    final end = d.to + _behind;
    final start = end - (rangeSeconds[range] ?? (d.to - d.from));
    final last = d.lastTime(k);
    final summary = '$title, $range. Average ${fmtMetric(k, stat.avg)}, lowest ${fmtMetric(k, stat.min)}, highest ${fmtMetric(k, stat.max)}.';
    return Padding(padding: const EdgeInsets.only(bottom: 12), child: Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text(title, style: TextStyle(color: context.c.ink, fontWeight: FontWeight.w700, fontSize: 15.5))),
        if (selV != null)
          Pill('${axisLabel(range == '7d' ? '24h' : range, DateTime.fromMillisecondsSinceEpoch(sel!.t * 1000))}  ${fmtMetric(k, selV)}', context.c.brand)
        else ...[
          Pill('avg ${fmtMetric(k, stat.avg)}', context.c.brand),
          const SizedBox(width: 6),
          Pill('peak ${fmtMetric(k, stat.max)}', _levelColor(peakLv, context.c.muted)),
        ],
      ]),
      if (th != null && (th.warning != null || th.critical != null))
        Padding(padding: const EdgeInsets.only(top: 4), child: Text(
          '${[if (th.warning != null) 'warning at ${fmtMetric(k, th.warning)}', if (th.critical != null) 'critical at ${fmtMetric(k, th.critical)}'].join(', ')} (set by the server)',
          style: TextStyle(color: context.c.warn, fontSize: 12))),
      if (k == 'load' && d.cores != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text('${d.cores} cores. A steady load above that many means the machine is saturated.', style: TextStyle(color: context.c.muted, fontSize: 12))),
      if (growth != null && growth.abs() >= 0.05) Padding(padding: const EdgeInsets.only(top: 6), child: Pill('${growth >= 0 ? '+' : ''}${growth.toStringAsFixed(1)}% per day', growth > 1 ? context.c.warn : context.c.muted)),
      const SizedBox(height: 8),
      Semantics(
        label: summary, container: true, excludeSemantics: true,
        child: SizedBox(height: k == 'cpu' ? 120 : 92, child: LayoutBuilder(builder: (context, box) {
          final painter = _ChartPainter(
            segments: d.segments(k), tMin: start, tMax: end, kind: k, color: color, step: d.step,
            warn: th?.warning, crit: th?.critical, grid: context.c.border, text: context.c.muted, warnColor: context.c.warn, critColor: context.c.bad,
            tailFrom: last, selected: selected, maxLoad: stat.max, minTemp: stat.min, maxTemp: stat.max,
          );
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (t) => _pick(d, k, t.localPosition.dx, box.maxWidth, start, end),
            onHorizontalDragUpdate: (t) => _pick(d, k, t.localPosition.dx, box.maxWidth, start, end),
            child: CustomPaint(size: Size(box.maxWidth, box.maxHeight), painter: painter),
          );
        })),
      ),
      Padding(padding: const EdgeInsets.only(top: 4), child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        for (var i = 0; i < 4; i++)
          Text(axisLabel(range, DateTime.fromMillisecondsSinceEpoch((start + (end - start) * i ~/ 3) * 1000)), style: TextStyle(color: context.c.muted, fontSize: 11)),
      ])),
    ])));
  }

  void _pick(MetricsHistory d, String k, double dx, double width, int start, int end) {
    const left = _ChartPainter.leftPad;
    final w = math.max(1.0, width - left);
    final t = start + ((dx - left) / w).clamp(0.0, 1.0) * (end - start);
    MetricPoint? best;
    for (final p in d.points) {
      if (p[k] == null) continue;
      if (best == null || (p.t - t).abs() < (best.t - t).abs()) best = p;
    }
    if (best != null && (best.t - t).abs() <= 3 * d.step) setState(() => selected = best!.t);
  }

  Widget _table(MetricsHistory d) => Panel(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Summary for the last ${rangeLabels[range]}', style: TextStyle(color: context.c.ink, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Table(columnWidths: const {0: FlexColumnWidth(1.6)}, children: [
            TableRow(children: [for (final x in ['', 'Lowest', 'Average', 'Highest']) Padding(padding: const EdgeInsets.only(bottom: 4), child: Text(x, textAlign: x.isEmpty ? TextAlign.start : TextAlign.end, style: TextStyle(color: context.c.muted, fontSize: 12, fontWeight: FontWeight.w600)))]),
            for (final k in metricKeys)
              TableRow(children: [
                Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: Text(metricChipTitles[k]!, style: TextStyle(color: context.c.ink, fontSize: 13.5))),
                for (final v in [d.summary[k]?.min, d.summary[k]?.avg, d.summary[k]?.max])
                  Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: Text(d.summary[k] == null ? 'unavailable' : fmtMetric(k, v), textAlign: TextAlign.end, style: TextStyle(color: d.summary[k] == null ? context.c.muted : context.c.ink, fontSize: 13.5))),
              ]),
          ]),
        ]),
      );

  Widget _notes(MetricsHistory d) {
    final lines = <String>[];
    if (d.expected > 0) lines.add('Recorded ${d.samples} of about ${d.expected} readings (${(d.coverage * 100).round()}%). Gaps mean the panel was stopped or the machine was off; nothing is filled in.');
    final skew = fetchedAt != null && savedAt == null ? d.clockSkew(fetchedAt!) : null;
    lines.add(skew != null && skew.abs() > 120
        ? 'Times are shown in your phone\'s time. The panel\'s clock is ${skew.abs() ~/ 60} min ${skew > 0 ? 'ahead of' : 'behind'} your phone, so "ago" is measured on the panel\'s clock.'
        : 'Times are shown in your phone\'s time.');
    if (d.samplesWithErrors > 0) lines.add('${d.samplesWithErrors} reading${d.samplesWithErrors == 1 ? '' : 's'} could not be taken completely on the panel.');
    if (d.uptime != null) lines.add('Up ${formatUptime(d.uptime!)}${d.cores == null ? '' : ' - ${d.cores} cores'}${d.loadAverage.length == 3 ? ' - load ${d.loadAverage.map((x) => x.toStringAsFixed(2)).join(' ')}' : ''}.');
    return Padding(padding: const EdgeInsets.only(top: 12), child: Notice(lines.join('\n'), color: context.c.muted));
  }

  @override
  Widget build(BuildContext context) {
    final d = h;
    final shown = metric == 'all' ? metricKeys : [metric];
    return Scaffold(
      appBar: AppBar(title: Text('Performance - ${widget.serverName}', overflow: TextOverflow.ellipsis)),
      body: RefreshIndicator(
        onRefresh: () => _load(),
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 28), children: [
          SegmentedButton<String>(
            showSelectedIcon: false,
            segments: [for (final r in historyRanges) ButtonSegment(value: r, label: Text(rangeLabels[r]!))],
            selected: {range},
            onSelectionChanged: (s) => _setRange(s.first),
          ),
          const SizedBox(height: 12),
          _banner(),
          SizedBox(height: 40, child: ListView(scrollDirection: Axis.horizontal, children: [
            for (final k in ['all', ...metricKeys])
              Padding(padding: const EdgeInsets.only(right: 8), child: ChoiceChip(
                label: Text(k == 'all' ? 'All' : metricChipTitles[k]!), selected: metric == k, onSelected: (_) => setState(() => metric = k))),
          ])),
          const SizedBox(height: 8),
          if (d == null && loading) const Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator())),
          if (d == null && !loading && error == null) const SizedBox.shrink(),
          if (d != null && d.isEmpty)
            Panel(child: Column(children: [
              const SizedBox(height: 8),
              IconBadge(Icons.query_stats_rounded, context.c.muted, size: 64),
              const SizedBox(height: 12),
              Text('No history yet', style: TextStyle(color: context.c.ink, fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Text('The panel records one reading a minute. History appears after it has been running for a few minutes.', textAlign: TextAlign.center, style: TextStyle(color: context.c.muted)),
              const SizedBox(height: 8),
            ])),
          if (d != null && !d.isEmpty) ...[
            for (final k in shown) _card(k, d),
            if (metric == 'all') _table(d),
            _notes(d),
          ],
        ]),
      ),
    );
  }
}

class _ChartPainter extends CustomPainter {
  static const leftPad = 36.0;
  final List<List<MetricPoint>> segments;
  final int tMin, tMax, step;
  final String kind;
  final Color color, grid, text, warnColor, critColor;
  final double? warn, crit, maxLoad, minTemp, maxTemp;
  final int? tailFrom, selected;

  _ChartPainter({
    required this.segments, required this.tMin, required this.tMax, required this.kind, required this.color, required this.step,
    required this.grid, required this.text, required this.warnColor, required this.critColor, this.warn, this.crit,
    this.tailFrom, this.selected, this.maxLoad, this.minTemp, this.maxTemp,
  });

  (double, double) get _y {
    switch (kind) {
      case 'load':
        return (0, math.max(1.0, (maxLoad ?? 1) * 1.15));
      case 'temp':
        final lo = ((minTemp ?? 30) - 5).floorToDouble(), hi = ((maxTemp ?? 60) + 5).ceilToDouble();
        return (lo, hi <= lo ? lo + 10 : hi);
      default:
        return (0, 100);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final (yMin, yMax) = _y;
    const top = 6.0, bottom = 4.0;
    final w = math.max(1.0, size.width - leftPad), h = math.max(1.0, size.height - top - bottom);
    double x(int t) => leftPad + ((t - tMin) / math.max(1, tMax - tMin)).clamp(0.0, 1.0) * w;
    double y(double v) => top + (1 - ((v - yMin) / (yMax - yMin)).clamp(0.0, 1.0)) * h;

    final gridPaint = Paint()..color = grid..strokeWidth = 1;
    for (final f in const [0.0, 0.5, 1.0]) {
      final v = yMin + (yMax - yMin) * (1 - f);
      final yy = top + f * h;
      canvas.drawLine(Offset(leftPad, yy), Offset(size.width, yy), gridPaint);
      final tp = TextPainter(text: TextSpan(text: fmtMetric(kind, v).replaceAll(' °C', '°'), style: TextStyle(color: text, fontSize: 10)), textDirection: TextDirection.ltr)..layout();
      tp.paint(canvas, Offset(0, (yy - tp.height / 2).clamp(0.0, size.height - tp.height)));
    }

    // After the last real reading nothing is known: grey it out so old data never looks current.
    final from = tailFrom;
    if (from != null && tMax - from > 3 * step) {
      canvas.drawRect(Rect.fromLTRB(x(from), top, size.width, top + h), Paint()..color = grid.withAlpha(90));
    }

    void dashed(double value, Color c) {
      if (value < yMin || value > yMax) return;
      final p = Paint()..color = c..strokeWidth = 1.2;
      final yy = y(value);
      for (double xx = leftPad; xx < size.width; xx += 9) {
        canvas.drawLine(Offset(xx, yy), Offset(math.min(xx + 5, size.width), yy), p);
      }
    }
    if (warn != null) dashed(warn!, warnColor);
    if (crit != null) dashed(crit!, critColor);

    final line = Paint()..color = color..strokeWidth = 2..style = PaintingStyle.stroke..strokeJoin = StrokeJoin.round;
    final fill = Paint()..color = color.withAlpha(36)..style = PaintingStyle.fill;
    for (final seg in segments) {
      if (seg.length == 1) {
        canvas.drawCircle(Offset(x(seg.first.t), y(seg.first[kind]!)), 2.6, Paint()..color = color);
        continue;
      }
      final path = Path()..moveTo(x(seg.first.t), y(seg.first[kind]!));
      for (final p in seg.skip(1)) { path.lineTo(x(p.t), y(p[kind]!)); }
      final area = Path.from(path)..lineTo(x(seg.last.t), top + h)..lineTo(x(seg.first.t), top + h)..close();
      canvas.drawPath(area, fill);
      canvas.drawPath(path, line);
    }

    final s = selected;
    if (s != null) {
      final sx = x(s);
      canvas.drawLine(Offset(sx, top), Offset(sx, top + h), Paint()..color = text..strokeWidth = 1);
      for (final seg in segments) {
        for (final p in seg) {
          if (p.t == s) canvas.drawCircle(Offset(sx, y(p[kind]!)), 4, Paint()..color = color);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_ChartPainter o) =>
      o.segments != segments || o.tMin != tMin || o.tMax != tMax || o.selected != selected || o.color != color || o.tailFrom != tailFrom || o.warn != warn || o.crit != crit;
}
