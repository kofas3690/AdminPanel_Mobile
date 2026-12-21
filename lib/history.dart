import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'models.dart';

/// The performance history of one server (panel 6.6.0, contract section 11). Everything here is tolerant:
/// a missing or odd field becomes "not available", never a made-up number.
const metricKeys = ['cpu', 'mem', 'disk', 'load', 'temp'];
const metricTitles = {'cpu': 'CPU', 'mem': 'Memory', 'disk': 'Disk usage', 'load': 'Load average', 'temp': 'Temperature'};
const metricChipTitles = {'cpu': 'CPU', 'mem': 'Memory', 'disk': 'Disk', 'load': 'Load', 'temp': 'Temperature'};
const historyRanges = ['1h', '6h', '24h', '7d'];
const dashboardRanges = ['1h', '6h', '24h', '7d', '30d']; // panel 7.9.45 (features.metrics_dashboard)
const rangeLabels = {'1h': '1 h', '6h': '6 h', '24h': '24 h', '7d': '7 d', '30d': '30 d'};
const rangeSeconds = {'1h': 3600, '6h': 21600, '24h': 86400, '7d': 604800, '30d': 2592000};
const netKeys = ['rx', 'tx']; // network down and up, bytes a second (panel 7.9.45)
const diskKeys = ['dr', 'dw']; // disk reads and writes, bytes a second (panel 7.9.54)
const dataKeys = [...metricKeys, ...netKeys, ...diskKeys];
const minZoomSeconds = 600; // the panel refuses a shorter window
const maxHistoryPoints = 1000; // the panel sends at most 241; this only bounds a misbehaving server

double? _num(Object? v) => v is num && v.isFinite ? v.toDouble() : null;
int _int(Object? v) => v is num && v.isFinite ? v.toInt() : 0;

class MetricPoint {
  final int t; // Unix seconds on the panel's clock: the start of the bucket
  final Map<String, double?> values;
  final double? cpuPeak; // highest one-minute CPU reading inside the bucket
  final List<String> errors; // readings that failed inside the bucket
  const MetricPoint(this.t, this.values, {this.cpuPeak, this.errors = const []});
  double? operator [](String k) => values[k];
}

class MetricStat {
  final double min, avg, max;
  final int samples;
  const MetricStat(this.min, this.avg, this.max, this.samples);
}

class Threshold {
  final double? warning, critical;
  const Threshold(this.warning, this.critical);
}

class MetricsHistory {
  final String range;
  final int from, to, step; // panel clock, Unix seconds
  final int serverNow; // the panel's clock when it answered (envelope server_time), 0 if missing
  final List<MetricPoint> points;
  final Map<String, MetricStat> summary; // exact min/avg/max from the raw one-minute samples
  final Map<String, bool> available;
  final Map<String, double?> current;
  final int? sampleAt, currentAge;
  final int? cores, uptime;
  final List<double> loadAverage;
  final Map<String, Threshold> thresholds; // the panel's own alert levels, display only
  final double coverage;
  final int samples, expected;
  final bool collectorStale;
  final int? lastSampleAt;
  final int samplesWithErrors, failures;
  final String? lastError;
  final int retention;

  const MetricsHistory({
    required this.range, required this.from, required this.to, required this.step, this.serverNow = 0,
    this.points = const [], this.summary = const {}, this.available = const {}, this.current = const {},
    this.sampleAt, this.currentAge, this.cores, this.uptime, this.loadAverage = const [], this.thresholds = const {},
    this.coverage = 0, this.samples = 0, this.expected = 0, this.collectorStale = false, this.lastSampleAt,
    this.samplesWithErrors = 0, this.failures = 0, this.lastError, this.retention = 0,
  });

  bool get isEmpty => points.isEmpty;
  bool get hasNet => has('rx') || has('tx'); // panel 7.9.45
  bool get hasDisk => has('dr') || has('dw'); // panel 7.9.54
  bool has(String k) => (available[k] ?? false) && summary[k] != null;

  static MetricsHistory? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null) return null;
    final from = _int(d['from']), to = _int(d['to']), step = _int(d['step_seconds']);
    if (to <= 0 || to <= from || step <= 0) return null; // not a history answer
    final pts = <MetricPoint>[];
    final raw = d['points'];
    if (raw is List) {
      for (final p in raw) {
        if (p is! Map || p['t'] is! num) continue;
        if (pts.length >= maxHistoryPoints) break;
        pts.add(MetricPoint(
          _int(p['t']), {for (final k in dataKeys) k: _num(p[k])},
          cpuPeak: _num(p['cpu_peak']),
          errors: p['errors'] is List ? [for (final e in p['errors'] as List) if (e is String) e] : const [],
        ));
      }
    }
    pts.sort((a, b) => a.t.compareTo(b.t));
    final sum = <String, MetricStat>{};
    final s = d['summary'];
    if (s is Map) {
      for (final k in dataKeys) {
        final m = s[k];
        if (m is! Map) continue;
        final mn = _num(m['min']), av = _num(m['avg']), mx = _num(m['max']);
        if (mn != null && av != null && mx != null) sum[k] = MetricStat(mn, av, mx, _int(m['samples']));
      }
    }
    final av = d['available'];
    final cur = d['current'];
    final host = d['host'] is Map ? d['host'] as Map : const {};
    final th = <String, Threshold>{};
    if (d['thresholds'] is Map) {
      for (final k in metricKeys) {
        final t = (d['thresholds'] as Map)[k];
        if (t is! Map) continue;
        final w = _num(t['warning']), c = _num(t['critical']);
        if (w != null || c != null) th[k] = Threshold(w, c);
      }
    }
    final cov = d['coverage'] is Map ? d['coverage'] as Map : const {};
    final col = d['collector'] is Map ? d['collector'] as Map : const {};
    final st = json is Map && json['server_time'] is Map ? json['server_time'] as Map : const {};
    return MetricsHistory(
      range: d['range'] is String ? d['range'] as String : '', from: from, to: to, step: step, serverNow: _int(st['epoch']),
      points: pts, summary: sum,
      available: {for (final k in dataKeys) k: av is Map ? av[k] == true : sum.containsKey(k)},
      current: {for (final k in dataKeys) k: cur is Map ? _num(cur[k]) : null},
      sampleAt: cur is Map && cur['sample_at'] is num ? _int(cur['sample_at']) : null,
      currentAge: cur is Map && cur['age_seconds'] is num ? _int(cur['age_seconds']) : null,
      cores: host['cores'] is num ? _int(host['cores']) : null,
      uptime: host['uptime_seconds'] is num ? _int(host['uptime_seconds']) : null,
      loadAverage: host['load_average'] is List ? [for (final x in host['load_average'] as List) if (_num(x) != null) _num(x)!] : const [],
      thresholds: th, coverage: _num(cov['ratio']) ?? 0, samples: _int(cov['samples']), expected: _int(cov['expected']),
      collectorStale: col['stale'] == true, lastSampleAt: col['last_sample_at'] is num ? _int(col['last_sample_at']) : null,
      samplesWithErrors: _int(col['samples_with_errors']), failures: _int(col['failures_since_start']),
      lastError: col['last_error'] is String ? col['last_error'] as String : null, retention: _int(d['retention_seconds']),
    );
  }

  /// The points of one metric as runs of connected readings. A missing reading or a hole longer than two steps
  /// (the panel was stopped, the machine was off) ends a run, so a chart never draws a line across a gap.
  List<List<MetricPoint>> segments(String k) {
    final out = <List<MetricPoint>>[];
    var cur = <MetricPoint>[];
    MetricPoint? prev;
    void flush() { if (cur.isNotEmpty) { out.add(cur); cur = <MetricPoint>[]; } }
    for (final p in points) {
      if (p[k] == null) { flush(); prev = null; continue; }
      if (prev != null && p.t - prev.t > 2 * step) flush();
      cur.add(p);
      prev = p;
    }
    flush();
    return out;
  }

  /// Time of the newest real reading of [k], or null.
  int? lastTime(String k) {
    for (var i = points.length - 1; i >= 0; i--) { if (points[i][k] != null) return points[i].t; }
    return null;
  }

  /// How fast a metric (disk usage) moved per day over the window; null when there is less than 6 hours of data.
  double? perDay(String k) {
    final s = [for (final p in points) if (p[k] != null) p];
    if (s.length < 2) return null;
    final span = s.last.t - s.first.t;
    if (span < 6 * 3600) return null;
    return (s.last[k]! - s.first[k]!) / span * 86400;
  }

  /// 'critical' or 'warning' when [v] is at or past the panel's alert level for [k], else null.
  String? level(String k, double v) {
    final t = thresholds[k];
    if (t == null) return null;
    if (t.critical != null && v >= t.critical!) return 'critical';
    if (t.warning != null && v >= t.warning!) return 'warning';
    return null;
  }

  /// Panel clock minus phone clock, in seconds, at the moment the answer arrived (only when the panel told us its time).
  int? clockSkew(int phoneEpoch) => serverNow > 0 ? serverNow - phoneEpoch : null;
}

/// Bytes a second, as people read them: 820 B/s, 14 KB/s, 3.2 MB/s.
String fmtRate(double? v) {
  if (v == null) return 'n/a';
  const units = ['B/s', 'KB/s', 'MB/s', 'GB/s'];
  var x = v.abs(), i = 0;
  while (x >= 1000 && i < units.length - 1) { x /= 1000; i++; }
  return '${x.toStringAsFixed(x < 10 && i > 0 ? 1 : 0)} ${units[i]}';
}

/// Bytes, as people read them: 820 B, 14 MB, 1.2 GB.
String fmtSize(double? v) {
  if (v == null) return 'n/a';
  const units = ['B', 'kB', 'MB', 'GB', 'TB'];
  var x = v.abs(), i = 0;
  while (x >= 1000 && i < units.length - 1) { x /= 1000; i++; }
  return '${x.toStringAsFixed(x < 10 && i > 0 ? 1 : 0)} ${units[i]}';
}

String fmtMetric(String k, double? v) {
  if (v == null) return 'n/a';
  switch (k) {
    case 'rx':
    case 'tx':
    case 'net':
    case 'dr':
    case 'dw':
    case 'dio':
      return fmtRate(v);
    case 'ctrcpu':
      return '${v.toStringAsFixed(v >= 100 ? 0 : 1)} %';
    case 'ctrmem':
      return fmtSize(v);
    case 'ms':
      return v >= 1000 ? '${(v / 1000).toStringAsFixed(1)} s' : '${v.round()} ms';
    case 'load':
      return v.toStringAsFixed(2);
    case 'temp':
      return '${v.round()} °C';
    default:
      return v >= 100 ? '100%' : '${v.toStringAsFixed(v < 10 ? 1 : 0)}%';
  }
}

/// The metric an alert's deep link names ("disk", "memory") as one of [metricKeys], or 'all' when it is unknown.
String metricFromLink(String? name) {
  final k = name == 'memory' ? 'mem' : name;
  return k != null && metricKeys.contains(k) ? k : 'all';
}

const _wd = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

const _mo = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
String _hm(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// The label under a chart: a clock time for ranges up to a day, a weekday and date for a week, a date for a month.
String axisLabel(String range, DateTime t) => range == '30d'
    ? '${t.day} ${_mo[t.month - 1]}'
    : range == '7d'
        ? '${_wd[t.weekday - 1]} ${t.day}'
        : _hm(t);

/// The same for any span of seconds (a zoomed window).
String axisLabelSpan(int span, DateTime t) => axisLabel(span > 10 * 86400 ? '30d' : span > 2 * 86400 ? '7d' : '24h', t);

/// One moment, for the value under a finger: the time, and the day too when the span is longer than a day.
String momentLabel(int span, DateTime t) => span > 86400 ? '${_wd[t.weekday - 1]} ${t.day} ${_hm(t)}' : _hm(t);

/// The response time of one Uptime monitor over a range or window (panel 7.9.45, contract section 43).
class MonitorSeries {
  final String id, name, kind, status;
  final List<MetricPoint> points; // values: 'ms' (null when no check passed), 'ok' (share of checks that passed, 0 to 1)
  const MonitorSeries(this.id, this.name, this.kind, this.status, this.points);

  List<List<MetricPoint>> segments(int step) {
    final out = <List<MetricPoint>>[];
    var cur = <MetricPoint>[];
    MetricPoint? prev;
    for (final p in points) {
      if (p['ms'] == null || (prev != null && p.t - prev.t > 2 * step)) { if (cur.isNotEmpty) out.add(cur); cur = <MetricPoint>[]; }
      if (p['ms'] != null) cur.add(p);
      prev = p;
    }
    if (cur.isNotEmpty) out.add(cur);
    return out;
  }

  /// Buckets in which a check failed: (start, share failed).
  List<(int, double)> failures() => [for (final p in points) if ((p['ok'] ?? 1) < 1) (p.t, 1 - (p['ok'] ?? 1))];

  MetricStat? get stat {
    final v = [for (final p in points) if (p['ms'] != null) p['ms']!];
    if (v.isEmpty) return null;
    return MetricStat(v.reduce(math.min), v.reduce((a, b) => a + b) / v.length, v.reduce(math.max), v.length);
  }

  double? get uptime {
    if (points.isEmpty) return null;
    return points.map((p) => p['ok'] ?? 0).reduce((a, b) => a + b) / points.length * 100;
  }
}

/// One container's CPU (% of one core) and memory (bytes) over a range or window (panel 7.9.54, contract section 46).
class ContainerSeries {
  final String name;
  final List<MetricPoint> points; // values: 'cpu', 'mem'
  const ContainerSeries(this.name, this.points);

  List<List<MetricPoint>> segments(String k, int step) {
    final out = <List<MetricPoint>>[];
    var cur = <MetricPoint>[];
    for (final p in points) {
      if (p[k] == null) continue;
      if (cur.isNotEmpty && p.t - cur.last.t > 2 * step) { out.add(cur); cur = <MetricPoint>[]; }
      cur.add(p);
    }
    if (cur.isNotEmpty) out.add(cur);
    return out;
  }

  double? last(String k) {
    for (final p in points.reversed) { if (p[k] != null) return p[k]; }
    return null;
  }

  double? max(String k) {
    final v = [for (final p in points) if (p[k] != null) p[k]!];
    return v.isEmpty ? null : v.reduce(math.max);
  }
}

class ContainerSeriesList {
  final int from, to, step;
  final bool engine;
  final List<ContainerSeries> containers;
  const ContainerSeriesList(this.from, this.to, this.step, this.engine, this.containers);

  static ContainerSeriesList? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['containers'] is! List) return null;
    final out = <ContainerSeries>[];
    for (final c in (d['containers'] as List).take(12)) {
      if (c is! Map || c['name'] is! String) continue;
      final pts = <MetricPoint>[];
      if (c['points'] is List) {
        for (final p in c['points'] as List) {
          if (p is! List || p.length < 3 || p[0] is! num) continue;
          if (pts.length >= maxHistoryPoints) break;
          pts.add(MetricPoint(_int(p[0]), {'cpu': _num(p[1]), 'mem': _num(p[2])}));
        }
      }
      pts.sort((a, b) => a.t.compareTo(b.t));
      final name = c['name'] as String;
      out.add(ContainerSeries(name.length > 80 ? name.substring(0, 80) : name, pts));
    }
    return ContainerSeriesList(_int(d['from']), _int(d['to']), math.max(60, _int(d['step_seconds'])), d['engine'] != false, out);
  }

  double maxOf(String k) => containers.map((c) => c.max(k) ?? 0.0).fold<double>(0.0, (a, b) => math.max(a, b));
}

class MonitorSeriesList {
  final int from, to, step;
  final List<MonitorSeries> monitors;
  const MonitorSeriesList(this.from, this.to, this.step, this.monitors);

  static MonitorSeriesList? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['monitors'] is! List) return null;
    final out = <MonitorSeries>[];
    for (final m in d['monitors'] as List) {
      if (m is! Map || m['id'] is! String) continue;
      final pts = <MetricPoint>[];
      if (m['points'] is List) {
        for (final p in m['points'] as List) {
          if (p is! List || p.length < 3 || p[0] is! num) continue;
          if (pts.length >= maxHistoryPoints) break;
          pts.add(MetricPoint(_int(p[0]), {'ok': _num(p[1]), 'ms': _num(p[2])}));
        }
      }
      pts.sort((a, b) => a.t.compareTo(b.t));
      out.add(MonitorSeries(m['id'] as String, m['name'] is String ? m['name'] as String : '', m['kind'] is String ? m['kind'] as String : '',
          m['status'] is String ? m['status'] as String : '', pts));
    }
    return MonitorSeriesList(_int(d['from']), _int(d['to']), math.max(60, _int(d['step_seconds'])), out);
  }
}

class CachedHistory {
  final MetricsHistory history;
  final int savedAt; // phone clock, Unix seconds
  const CachedHistory(this.history, this.savedAt);
}

/// The last good answer per server and range, kept so the screen can still show something offline (clearly labelled
/// as saved). Plain files in the app's cache folder: no secrets inside, bounded to one small file per server and
/// range, deleted with the server, and safe to lose (Android may clear it).
class HistoryCache {
  HistoryCache({Directory? dir}) : _dir = dir;
  final Directory? _dir;
  static const maxBytes = 200000;

  Directory get _d => _dir ?? Directory('${Directory.systemTemp.path}/adminpanel_history');
  static String _safe(String s) => s.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
  File _f(String serverId, String range) => File('${_d.path}/${_safe(serverId)}__${_safe(range)}.json');

  Future<void> save(String serverId, String range, Object? rawJson, {int? now}) async {
    try {
      final text = jsonEncode({'saved_at': now ?? DateTime.now().millisecondsSinceEpoch ~/ 1000, 'body': rawJson});
      if (text.length > maxBytes) return;
      await _d.create(recursive: true);
      await _f(serverId, range).writeAsString(text);
    } catch (_) {}
  }

  Future<CachedHistory?> load(String serverId, String range) async {
    try {
      final f = _f(serverId, range);
      if (!await f.exists()) return null;
      final j = jsonDecode(await f.readAsString());
      if (j is! Map) return null;
      final h = MetricsHistory.tryParse(j['body']);
      return h == null ? null : CachedHistory(h, _int(j['saved_at']));
    } catch (_) {
      return null;
    }
  }

  Future<void> deleteServer(String serverId) async {
    try {
      final d = _d;
      if (!await d.exists()) return;
      final prefix = '${_safe(serverId)}__';
      await for (final e in d.list()) {
        if (e is File && e.uri.pathSegments.last.startsWith(prefix)) await e.delete();
      }
    } catch (_) {}
  }
}
