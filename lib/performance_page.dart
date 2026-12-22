import 'dart:async';
import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'history.dart';
import 'models.dart';
import 'ui.dart';
import 'home_look.dart';
import 'tips.dart';

int _nowSec() => DateTime.now().millisecondsSinceEpoch ~/ 1000;

/// CPU, memory, disk, load and temperature over 1 h, 6 h, 24 h or 7 d, drawn from what the panel recorded.
/// With panel 7.9.45 (features.metrics_dashboard) it is the web Dashboard on the phone: also 30 d, network down and
/// up, the Uptime monitors' response times, and double-tap to zoom into a stretch (fetched as a window, not cached).
/// Rules this screen keeps: it never implies fresh data when the panel is unreachable (saved data is labelled with
/// its age and the chart greys out after the last real reading), a missing reading is "unavailable" rather than 0,
/// and gaps in the recording stay gaps.
class PerformancePage extends StatefulWidget {
  final PanelClient client;
  final String serverId, serverName;
  final HistoryCache cache;
  final Future<void> Function() onRevoked; // the panel said 401
  final String? initialMetric; // from an alert such as "Disk 91%"
  final bool dashboard; // panel 7.9.45: 30 d, zoom, network, monitors
  final bool containers; // panel 7.9.54: disk reads and writes, and each container
  const PerformancePage({super.key, required this.client, required this.serverId, required this.serverName, required this.cache, required this.onRevoked, this.initialMetric, this.dashboard = false, this.containers = false});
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
  List<int>? zoom; // [start, end] on the panel clock while zoomed (panel 7.9.45)
  MonitorSeriesList? mons; // the monitors' response times (panel 7.9.45)
  ContainerSeriesList? ctrs; // each container's CPU and memory (panel 7.9.54)
  int _tapT = 0; // where the first tap of a double-tap landed (panel clock)

  @override
  void initState() {
    super.initState();
    _load();
    timer = Timer.periodic(const Duration(seconds: 60), (_) { if (zoom == null) _load(quiet: true); });
  }

  @override
  void dispose() { timer?.cancel(); seq++; super.dispose(); }

  Future<void> _load({bool quiet = false}) async {
    final my = ++seq, r = range, z = zoom;
    if (!quiet && mounted) setState(() => loading = true);
    if (widget.dashboard) _loadMonitors(my, r, z);
    if (widget.containers) _loadContainers(my, r, z);
    if (h == null && z == null) {
      final c = await widget.cache.load(widget.serverId, r); // something to look at while the panel answers, labelled as saved
      if (!mounted || my != seq) return;
      if (c != null && h == null) setState(() { h = c.history; savedAt = c.savedAt; });
    }
    try {
      final raw = await widget.client.metricsHistory(r, start: z?[0], end: z?[1]);
      final parsed = MetricsHistory.tryParse(raw);
      if (parsed == null) throw const ApiError(0, 'The panel sent a history this app does not understand.');
      if (z == null) await widget.cache.save(widget.serverId, r, raw);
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

  Future<void> _loadMonitors(int my, String r, List<int>? z) async {
    try {
      final m = MonitorSeriesList.tryParse(await widget.client.metricsMonitors(r, start: z?[0], end: z?[1]));
      if (!mounted || my != seq || m == null) return;
      setState(() => mons = m);
    } catch (_) {} // the monitors are extra: the metrics say what went wrong
  }

  Future<void> _loadContainers(int my, String r, List<int>? z) async {
    try {
      final c = ContainerSeriesList.tryParse(await widget.client.metricsContainers(r, start: z?[0], end: z?[1]));
      if (!mounted || my != seq || c == null) return;
      setState(() => ctrs = c);
    } catch (_) {} // extra, as the monitors are
  }

  void _setRange(String r) {
    if (r == range && zoom == null) return;
    seq++;
    setState(() { range = r; zoom = null; mons = null; ctrs = null; h = null; savedAt = null; fetchedAt = null; error = null; selected = null; loading = true; });
    _load();
  }

  /// The time the charts span: the zoomed window, or the range ending now.
  (int, int) _span(MetricsHistory d) {
    final z = zoom;
    if (z != null) return (z[0], z[1]);
    final end = d.to + _behind;
    return (end - (rangeSeconds[range] ?? (d.to - d.from)), end);
  }

  int get _panelNow => (h?.serverNow ?? 0) > 0 ? h!.serverNow + (_nowSec() - (fetchedAt ?? _nowSec())) : _nowSec();

  void _setZoom(List<int>? z) {
    seq++;
    setState(() { zoom = z; selected = null; error = null; loading = true; if (z != null) savedAt = null; });
    _load();
  }

  /// Double-tap: a quarter of what is shown, centred on that moment, 10 minutes at least.
  void _zoomAt(int t) {
    final d = h;
    if (d == null || !widget.dashboard || savedAt != null) return;
    final (a, b) = _span(d);
    final span = math.max(minZoomSeconds, (b - a) ~/ 4);
    if (span >= b - a && zoom != null) return; // already as close as it goes
    var s = t - span ~/ 2, e = s + span;
    final now = _panelNow;
    if (e > now) { s -= e - now; e = now; }
    _setZoom([s, e]);
  }

  void _zoomOut() {
    final z = zoom, d = h;
    if (z == null || d == null) return;
    final span = (z[1] - z[0]) * 2, full = rangeSeconds[range] ?? span;
    if (span >= full) { _setZoom(null); return; }
    final now = _panelNow;
    var s = (z[0] + z[1]) ~/ 2 - span ~/ 2, e = s + span;
    if (e > now) { s -= e - now; e = now; }
    _setZoom([s, e]);
  }

  /// The point nearest [t] that has [k], if one is close enough to be the same moment.
  static MetricPoint? _near(List<MetricPoint> pts, String k, int? t, int step) {
    if (t == null) return null;
    MetricPoint? best;
    for (final p in pts) {
      if (p[k] == null) continue;
      if (best == null || (p.t - t).abs() < (best.t - t).abs()) best = p;
    }
    return best != null && (best.t - t).abs() <= step ? best : null;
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

  /// 0.74.0, the new look: the latest reading of CPU, memory or disk (or the one at the moment touched on a chart) on a
  /// big segmented gauge above the charts, which stay. With any other choice (All, Load, Network...) it shows memory.
  /// Amber or red past the panel's own alert levels. Nothing is shown when the reading is missing (never a made-up 0).
  Widget _gauge(MetricsHistory d) {
    final k = metric == 'cpu' || metric == 'disk' ? metric : 'mem';
    if (!(d.available[k] ?? false)) return const SizedBox.shrink();
    final sel = _near(d.points, k, selected, d.step);
    MetricPoint? p = sel;
    if (p == null) {
      for (final x in d.points.reversed) {
        if (x[k] != null) { p = x; break; }
      }
    }
    final double? v = p == null ? null : p[k];   // (not p?[k]: kept plain, see the 0.70.0 build report)
    if (v == null) return const SizedBox.shrink();
    final c = context.c;
    final th = d.thresholds[k];
    final crit = th?.critical, warn = th?.warning;
    final col = crit != null && v >= crit ? c.bad : warn != null && v >= warn ? c.warn : c.brand;
    final word = k == 'cpu' ? 'Busy' : k == 'disk' ? 'Full' : 'In use';
    final stat = d.summary[k];
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Semantics(
        label: '${metricTitles[k]} ${v.round()} percent',
        child: Column(children: [
          SegmentGauge(
            fraction: v / 100, color: col,
            // 0.75.9: only the name and the number inside the arc; the line saying which moment it is goes below, where
            // it has room (inside, it ran into the segments)
            child: ExcludeSemantics(child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(metricTitles[k]!, style: TextStyle(color: c.muted, fontSize: 13)),
              Text('${v.round()}%', style: TextStyle(color: c.ink, fontSize: 40, fontWeight: FontWeight.w700, height: 1.1, letterSpacing: -1)),
            ])),
          ),
          Padding(padding: const EdgeInsets.only(bottom: 4), child: Text(gaugeCaption(word, p!.t, touched: sel != null),
              textAlign: TextAlign.center, style: TextStyle(color: col, fontSize: 13, fontWeight: FontWeight.w600))),
          if (stat != null) Text('lowest ${stat.min.round()}% - average ${stat.avg.round()}% - highest ${stat.max.round()}%',
              style: TextStyle(color: c.muted, fontSize: 12.5)),
        ]),
      ),
    );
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
    final sel = _near(d.points, k, selected, d.step);
    final selV = sel?[k];
    final growth = k == 'disk' ? d.perDay('disk') : null;
    final peakLv = d.level(k, stat.max);
    final (start, end) = _span(d);
    final last = d.lastTime(k);
    final summary = '$title, ${_whenWords()}. Average ${fmtMetric(k, stat.avg)}, lowest ${fmtMetric(k, stat.min)}, highest ${fmtMetric(k, stat.max)}.';
    return Padding(padding: const EdgeInsets.only(bottom: 12), child: Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text(title, style: TextStyle(color: context.c.ink, fontWeight: FontWeight.w700, fontSize: 15.5))),
        if (selV != null)
          Pill('${momentLabel(end - start, DateTime.fromMillisecondsSinceEpoch(sel!.t * 1000))}  ${fmtMetric(k, selV)}', context.c.brand)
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
          return _touch(d.points, k, d.step, box.maxWidth, start, end, CustomPaint(size: Size(box.maxWidth, box.maxHeight), painter: painter));
        })),
      ),
      _axis(start, end),
    ])));
  }

  /// Touch a chart to read it (every chart shows that moment); double-tap to zoom in there (panel 7.9.45).
  Widget _touch(List<MetricPoint> pts, String k, int step, double width, int start, int end, Widget child) {
    int at(double dx) {
      const left = _ChartPainter.leftPad;
      final w = math.max(1.0, width - left);
      return (start + ((dx - left) / w).clamp(0.0, 1.0) * (end - start)).round();
    }
    void pick(double dx) {
      final t = at(dx);
      MetricPoint? best;
      for (final p in pts) {
        if (p[k] == null) continue;
        if (best == null || (p.t - t).abs() < (best.t - t).abs()) best = p;
      }
      if (best != null && (best.t - t).abs() <= 3 * step) setState(() => selected = best!.t);
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (t) => pick(t.localPosition.dx),
      onHorizontalDragUpdate: (t) => pick(t.localPosition.dx),
      onDoubleTapDown: widget.dashboard ? (t) => _tapT = at(t.localPosition.dx) : null,
      onDoubleTap: widget.dashboard ? () => _zoomAt(_tapT) : null,
      child: child,
    );
  }

  Widget _axis(int start, int end) => Padding(padding: const EdgeInsets.only(top: 4), child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        for (var i = 0; i < 4; i++)
          Text(zoom == null ? axisLabel(range, DateTime.fromMillisecondsSinceEpoch((start + (end - start) * i ~/ 3) * 1000))
              : axisLabelSpan(end - start, DateTime.fromMillisecondsSinceEpoch((start + (end - start) * i ~/ 3) * 1000)),
              style: TextStyle(color: context.c.muted, fontSize: 11)),
      ]));

  String _whenWords() {
    final z = zoom;
    if (z == null) return 'last ${rangeLabels[range]}';
    final a = DateTime.fromMillisecondsSinceEpoch(z[0] * 1000), b = DateTime.fromMillisecondsSinceEpoch(z[1] * 1000);
    return '${momentLabel(z[1] - z[0] > 3600 ? 90000 : 0, a)} to ${momentLabel(z[1] - z[0] > 3600 ? 90000 : 0, b)}';
  }

  /// Network down and up on one chart (panel 7.9.45).
  Widget _netCard(MetricsHistory d) => _pairCard(d, 'Network', 'net', ('rx', 'down', '↓'), ('tx', 'up', '↑'));

  /// Disk reads and writes on one chart (panel 7.9.54).
  Widget _diskCard(MetricsHistory d) => _pairCard(d, 'Disk reads and writes', 'dio', ('dr', 'read', 'R'), ('dw', 'written', 'W'));

  /// Two rates in bytes a second on one chart: network down and up, or disk reads and writes.
  Widget _pairCard(MetricsHistory d, String title, String kind, (String, String, String) a, (String, String, String) b) {
    final (k1, w1, m1) = a;
    final (k2, w2, m2) = b;
    final (start, end) = _span(d);
    final s1 = d.summary[k1], s2 = d.summary[k2];
    final sel = _near(d.points, k1, selected, d.step) ?? _near(d.points, k2, selected, d.step);
    final top = math.max(s1?.max ?? 0, s2?.max ?? 0);
    final c1 = context.c.brand, c2 = const Color(0xFF7C3AED);
    final last = [d.lastTime(k1), d.lastTime(k2)].whereType<int>().fold<int?>(null, (x, y) => x == null || y > x ? y : x);
    return Padding(padding: const EdgeInsets.only(bottom: 12), child: Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text(title, style: TextStyle(color: context.c.ink, fontWeight: FontWeight.w700, fontSize: 15.5))),
        if (sel != null)
          Pill('${momentLabel(end - start, DateTime.fromMillisecondsSinceEpoch(sel.t * 1000))}  $m1${fmtRate(sel[k1])} $m2${fmtRate(sel[k2])}', context.c.brand)
        else
          Pill('peak $m1${fmtRate(s1?.max)}', context.c.muted),
      ]),
      Padding(padding: const EdgeInsets.only(top: 4), child: Text.rich(TextSpan(style: TextStyle(color: context.c.muted, fontSize: 12), children: [
        TextSpan(text: '● ', style: TextStyle(color: c1)), TextSpan(text: '$w1, average ${fmtRate(s1?.avg)}    '),
        TextSpan(text: '● ', style: TextStyle(color: c2)), TextSpan(text: '$w2, average ${fmtRate(s2?.avg)}'),
      ]))),
      const SizedBox(height: 8),
      Semantics(
        label: '$title, ${_whenWords()}. ${w1[0].toUpperCase()}${w1.substring(1)}: average ${fmtRate(s1?.avg)}, highest ${fmtRate(s1?.max)}. '
            '${w2[0].toUpperCase()}${w2.substring(1)}: average ${fmtRate(s2?.avg)}, highest ${fmtRate(s2?.max)}.',
        container: true, excludeSemantics: true,
        child: SizedBox(height: 92, child: LayoutBuilder(builder: (context, box) => _touch(d.points, k1, d.step, box.maxWidth, start, end, CustomPaint(
          size: Size(box.maxWidth, box.maxHeight),
          painter: _ChartPainter(segments: d.segments(k1), segments2: d.segments(k2), key2: k2, color2: c2, tMin: start, tMax: end, kind: kind, color: c1, step: d.step,
              grid: context.c.border, text: context.c.muted, warnColor: context.c.warn, critColor: context.c.bad, tailFrom: last, selected: selected, maxLoad: top),
        )))),
      ),
      _axis(start, end),
    ])));
  }

  /// Each container's CPU or memory, a line each, with a legend (panel 7.9.54).
  static const _ctrColors = [Color(0xFF3B82F6), Color(0xFFF59E0B), Color(0xFF10B981), Color(0xFFEF4444), Color(0xFF8B5CF6), Color(0xFF06B6D4), Color(0xFFEC4899), Color(0xFF84CC16)];

  /// A container's value at the touched moment, or its latest.
  String _ctrNow(ContainerSeries c, String k, String kind, int step) {
    if (selected == null) return fmtMetric(kind, c.last(k));
    final p = _near(c.points, k, selected, step);
    return fmtMetric(kind, p == null ? null : p[k]);
  }

  Widget _ctrCard(ContainerSeriesList cl, String k, int start, int end) {
    final kind = k == 'cpu' ? 'ctrcpu' : 'ctrmem';
    final cs = [for (final c in cl.containers) if (c.max(k) != null) c];
    final title = k == 'cpu' ? 'Containers: CPU' : 'Containers: memory';
    final lines = [for (var i = 0; i < cs.length; i++) (cs[i].segments(k, cl.step), k, _ctrColors[i % _ctrColors.length])];
    return Padding(padding: const EdgeInsets.only(bottom: 12), child: Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: TextStyle(color: context.c.ink, fontWeight: FontWeight.w700, fontSize: 15.5)),
      if (k == 'cpu')
        Padding(padding: const EdgeInsets.only(top: 2), child: Text('% of one processor core: a busy container can pass 100 %', style: TextStyle(color: context.c.muted, fontSize: 12))),
      const SizedBox(height: 8),
      if (cs.isEmpty)
        Text(cl.engine ? 'No container ran in this time, or the readings start with panel 7.9.53.' : 'Docker is not installed.', style: TextStyle(color: context.c.muted, fontSize: 12.5))
      else ...[
        Semantics(
          label: '$title, ${_whenWords()}. ${[for (final c in cs) '${c.name}: now ${fmtMetric(kind, c.last(k))}, highest ${fmtMetric(kind, c.max(k))}'].join('. ')}.',
          container: true, excludeSemantics: true,
          child: SizedBox(height: 110, child: LayoutBuilder(builder: (context, box) => _touch(cs.first.points, k, cl.step, box.maxWidth, start, end, CustomPaint(
            size: Size(box.maxWidth, box.maxHeight),
            painter: _ChartPainter(segments: lines.first.$1, more: lines.skip(1).toList(), area: false, tMin: start, tMax: end, kind: kind, color: lines.first.$3, step: cl.step,
                grid: context.c.border, text: context.c.muted, warnColor: context.c.warn, critColor: context.c.bad, selected: selected, maxLoad: cl.maxOf(k)),
          )))),
        ),
        _axis(start, end),
        const SizedBox(height: 6),
        Wrap(spacing: 12, runSpacing: 4, children: [
          for (var i = 0; i < cs.length; i++)
            Text.rich(TextSpan(style: TextStyle(color: context.c.muted, fontSize: 12), children: [
              TextSpan(text: '● ', style: TextStyle(color: _ctrColors[i % _ctrColors.length])),
              TextSpan(text: '${cs[i].name} ${_ctrNow(cs[i], k, kind, cl.step)}'),
            ])),
        ]),
      ],
    ])));
  }

  /// One Uptime monitor's response time, failed checks in red (panel 7.9.45).
  Widget _monCard(MonitorSeries m, int step, int start, int end) {
    final st = m.stat, up = m.uptime;
    final sel = _near(m.points, 'ms', selected, step);
    final down = m.status == 'down';
    final last = m.points.isEmpty ? null : m.points.last.t;
    return Padding(padding: const EdgeInsets.only(bottom: 12), child: Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text(m.name, overflow: TextOverflow.ellipsis, style: TextStyle(color: context.c.ink, fontWeight: FontWeight.w700, fontSize: 15.5))),
        if (sel != null)
          Pill('${momentLabel(end - start, DateTime.fromMillisecondsSinceEpoch(sel.t * 1000))}  ${fmtMetric('ms', sel['ms'])}', context.c.brand)
        else ...[
          if (st != null) Pill('avg ${fmtMetric('ms', st.avg)}', context.c.brand),
          const SizedBox(width: 6),
          Pill(down ? 'down' : m.status == 'paused' ? 'paused' : up == null ? 'no checks' : '${up >= 99.95 ? '100' : up.toStringAsFixed(up >= 99 ? 2 : 1)}% up', down ? context.c.bad : context.c.muted),
        ],
      ]),
      Padding(padding: const EdgeInsets.only(top: 4), child: Text('${m.kind == 'http' ? 'Website' : m.kind == 'tcp' ? 'TCP port' : 'Ping'} response time. Red: checks that failed.',
          style: TextStyle(color: context.c.muted, fontSize: 12))),
      const SizedBox(height: 8),
      if (st == null && m.failures().isEmpty)
        Text('No checks in this time.', style: TextStyle(color: context.c.muted, fontSize: 12.5))
      else
        Semantics(
          label: '${m.name} response time, ${_whenWords()}. ${st == null ? 'No check passed.' : 'Average ${fmtMetric('ms', st.avg)}, highest ${fmtMetric('ms', st.max)}.'} ${m.failures().length} stretches with failed checks.',
          container: true, excludeSemantics: true,
          child: SizedBox(height: 80, child: LayoutBuilder(builder: (context, box) => _touch(m.points, 'ms', step, box.maxWidth, start, end, CustomPaint(
            size: Size(box.maxWidth, box.maxHeight),
            painter: _ChartPainter(segments: m.segments(step), tMin: start, tMax: end, kind: 'ms', color: const Color(0xFF0891B2), step: step,
                grid: context.c.border, text: context.c.muted, warnColor: context.c.warn, critColor: context.c.bad, tailFrom: last, selected: selected,
                maxLoad: st?.max ?? 100, downs: m.failures()),
          )))),
        ),
      _axis(start, end),
    ])));
  }

  Widget _zoomBar() => Padding(padding: const EdgeInsets.only(bottom: 10), child: Panel(padding: const EdgeInsets.fromLTRB(14, 10, 10, 10), child: Row(children: [
        Icon(Icons.zoom_in_rounded, color: context.c.brand, size: 20),
        const SizedBox(width: 8),
        Expanded(child: Text(_whenWords(), style: TextStyle(color: context.c.ink, fontSize: 13.5, fontWeight: FontWeight.w600))),
        TextButton(onPressed: _zoomOut, child: const Text('Zoom out')),
        TextButton(onPressed: () => _setZoom(null), child: const Text('Back')),
      ])));

  Widget _table(MetricsHistory d) => Panel(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(zoom == null ? 'Summary for the last ${rangeLabels[range]}' : 'Summary, ${_whenWords()}', style: TextStyle(color: context.c.ink, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Table(columnWidths: const {0: FlexColumnWidth(1.6)}, children: [
            TableRow(children: [for (final x in ['', 'Lowest', 'Average', 'Highest']) Padding(padding: const EdgeInsets.only(bottom: 4), child: Text(x, textAlign: x.isEmpty ? TextAlign.start : TextAlign.end, style: TextStyle(color: context.c.muted, fontSize: 12, fontWeight: FontWeight.w600)))]),
            for (final k in [...metricKeys, if (d.hasNet) ...netKeys, if (d.hasDisk) ...diskKeys])
              TableRow(children: [
                Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: Text(k == 'rx' ? 'Network down' : k == 'tx' ? 'Network up' : k == 'dr' ? 'Disk reads' : k == 'dw' ? 'Disk writes' : metricChipTitles[k]!, style: TextStyle(color: context.c.ink, fontSize: 13.5))),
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
    final shown = metric == 'all' ? metricKeys : metricKeys.contains(metric) ? [metric] : const <String>[];
    final ms = mons?.monitors ?? const <MonitorSeries>[];
    final showNet = d != null && d.hasNet && (metric == 'all' || metric == 'net');
    final showDisk = d != null && d.hasDisk && (metric == 'all' || metric == 'dio');
    final cl = ctrs;
    final hasCtr = cl != null && cl.containers.isNotEmpty;
    final showCtr = d != null && hasCtr && (metric == 'all' || metric == 'ctr');
    final showMons = d != null && ms.isNotEmpty && (metric == 'all' || metric == 'mon');
    return Scaffold(
      appBar: plainBar(),
      body: RefreshIndicator(
        onRefresh: () => _load(),
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 28), children: [
          PageHeading('Performance', subtitle: widget.serverName),
          const ScreenTip('performance'),   // 0.72.0
          SegmentedButton<String>(
            showSelectedIcon: false,
            segments: [for (final r in widget.dashboard ? dashboardRanges : historyRanges) ButtonSegment(value: r, label: Text(rangeLabels[r]!))],
            selected: zoom == null ? {range} : const <String>{},
            emptySelectionAllowed: true,
            onSelectionChanged: (s) => _setRange(s.isEmpty ? range : s.first),
          ),
          if (widget.dashboard && zoom == null)
            Padding(padding: const EdgeInsets.only(top: 6), child: Text('Touch a chart to read every chart at that moment; double-tap to zoom in.',
                style: TextStyle(color: context.c.muted, fontSize: 12))),
          const SizedBox(height: 12),
          if (zoom != null) _zoomBar(),
          _banner(),
          SizedBox(height: 40, child: ListView(scrollDirection: Axis.horizontal, children: [
            for (final k in ['all', ...metricKeys, if (d != null && d.hasNet) 'net', if (d != null && d.hasDisk) 'dio', if (cl != null && cl.containers.isNotEmpty) 'ctr', if (ms.isNotEmpty) 'mon'])
              Padding(padding: const EdgeInsets.only(right: 8), child: ChoiceChip(
                label: Text(k == 'all' ? 'All' : k == 'net' ? 'Network' : k == 'dio' ? 'Disk I/O' : k == 'ctr' ? 'Containers' : k == 'mon' ? 'Monitors' : metricChipTitles[k]!), selected: metric == k, onSelected: (_) => setState(() => metric = k))),
          ])),
          const SizedBox(height: 8),
          if (d != null && !d.isEmpty) _gauge(d),   // 0.74.0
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
            // 0.76.0: on a tablet the charts go two by two (touching one still reads every chart at that moment)
            TwoUp(children: [
              for (final k in shown) _card(k, d),
              if (showNet) _netCard(d),
              if (showDisk) _diskCard(d),
              if (showCtr) ...[
                _ctrCard(ctrs!, 'cpu', _span(d).$1, _span(d).$2),
                _ctrCard(ctrs!, 'mem', _span(d).$1, _span(d).$2),
              ],
              if (showMons) ...[
                for (final m in ms) _monCard(m, mons!.step, _span(d).$1, _span(d).$2),
              ],
            ]),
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
  final double? warn, crit, maxLoad, minTemp, maxTemp; // maxLoad: the top for load, network and response time
  final int? tailFrom, selected;
  final List<List<MetricPoint>> segments2; // a second line (network up), drawn in color2
  final Color? color2;
  final List<(int, double)> downs; // buckets with failed checks: (start, share failed), drawn red behind the line
  final String key2; // the second line's value: 'tx' (network up) or 'dw' (disk writes)
  final List<(List<List<MetricPoint>>, String, Color)> more; // more lines (containers, 0.69.0), each its key and colour
  final bool area; // shade under the first line

  _ChartPainter({
    required this.segments, required this.tMin, required this.tMax, required this.kind, required this.color, required this.step,
    required this.grid, required this.text, required this.warnColor, required this.critColor, this.warn, this.crit,
    this.tailFrom, this.selected, this.maxLoad, this.minTemp, this.maxTemp, this.segments2 = const [], this.color2, this.downs = const [],
    this.key2 = 'tx', this.more = const [], this.area = true,
  });

  (double, double) get _y {
    switch (kind) {
      case 'load':
        return (0, math.max(1.0, (maxLoad ?? 1) * 1.15));
      case 'net':
      case 'dio':
        return (0, math.max(1000.0, (maxLoad ?? 1000) * 1.15));
      case 'ctrcpu':
        return (0, math.max(10.0, (maxLoad ?? 10) * 1.15));
      case 'ctrmem':
        return (0, math.max(1e6, (maxLoad ?? 1e6) * 1.15));
      case 'ms':
        return (0, math.max(10.0, (maxLoad ?? 10) * 1.15));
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

    for (final (t, share) in downs) {
      canvas.drawRect(Rect.fromLTRB(x(t), top, math.max(x(t) + 2, x(t + step)), top + h), Paint()..color = critColor.withAlpha((60 + 140 * share).round()));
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

    // the value each line draws: network is rx then tx, everything else its own key
    final k1 = switch (kind) { 'net' => 'rx', 'dio' => 'dr', 'ctrcpu' => 'cpu', 'ctrmem' => 'mem', _ => kind };
    void lines(List<List<MetricPoint>> segs, String k, Color c, bool area) {
      final line = Paint()..color = c..strokeWidth = 2..style = PaintingStyle.stroke..strokeJoin = StrokeJoin.round;
      final fill = Paint()..color = c.withAlpha(36)..style = PaintingStyle.fill;
      for (final seg in segs) {
        if (seg.length == 1) {
          canvas.drawCircle(Offset(x(seg.first.t), y(seg.first[k]!)), 2.6, Paint()..color = c);
          continue;
        }
        final path = Path()..moveTo(x(seg.first.t), y(seg.first[k]!));
        for (final p in seg.skip(1)) { path.lineTo(x(p.t), y(p[k]!)); }
        if (area) {
          final a = Path.from(path)..lineTo(x(seg.last.t), top + h)..lineTo(x(seg.first.t), top + h)..close();
          canvas.drawPath(a, fill);
        }
        canvas.drawPath(path, line);
      }
    }
    lines(segments, k1, color, area);
    if (segments2.isNotEmpty) lines(segments2, key2, color2 ?? color, false);
    for (final (sg, k, c) in more) { lines(sg, k, c, false); }

    // the shared crosshair: at the chosen moment on every chart, with a dot on this chart's nearest reading
    final s = selected;
    if (s != null && s >= tMin - step && s <= tMax + step) {
      final sx = x(s);
      canvas.drawLine(Offset(sx, top), Offset(sx, top + h), Paint()..color = text..strokeWidth = 1);
      void dot(List<List<MetricPoint>> segs, String k, Color c) {
        MetricPoint? best;
        for (final seg in segs) {
          for (final p in seg) {
            if (best == null || (p.t - s).abs() < (best.t - s).abs()) best = p;
          }
        }
        if (best != null && (best.t - s).abs() <= step) canvas.drawCircle(Offset(x(best.t), y(best[k]!)), 4, Paint()..color = c);
      }
      dot(segments, k1, color);
      if (segments2.isNotEmpty) dot(segments2, key2, color2 ?? color);
      for (final (sg, k, c) in more) { dot(sg, k, c); }
    }
  }

  @override
  bool shouldRepaint(_ChartPainter o) =>
      o.segments != segments || o.segments2 != segments2 || o.more != more || o.downs != downs || o.tMin != tMin || o.tMax != tMax || o.selected != selected || o.color != color || o.tailFrom != tailFrom || o.warn != warn || o.crit != crit;
}


/// The line under the gauge (0.75.9): which reading it shows, and from when ("In use at 13:00, the moment touched").
String gaugeCaption(String word, int t, {required bool touched}) {
  final d = DateTime.fromMillisecondsSinceEpoch(t * 1000);
  final hm = '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  return touched ? '$word at $hm, the moment touched' : '$word at $hm, the latest reading';
}
