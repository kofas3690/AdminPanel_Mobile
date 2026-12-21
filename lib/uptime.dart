import 'dart:math' as math;
import 'models.dart' show envelopeData;

/// Uptime monitors (panel 7.9.42, the web's Uptime page of 7.9.41; app 0.65.0).

String _s(Object? v, int n) => v is String ? (v.length > n ? v.substring(0, n) : v) : '';
int? _int(Object? v) => v is int ? v : null;
double? _num(Object? v) => v is num ? v.toDouble() : null;

const uptimeKinds = {'http': 'Website', 'tcp': 'TCP port', 'ping': 'Ping', 'container': 'Container', 'service': 'Service'};
const uptimeStatuses = ['up', 'down', 'pending', 'paused', 'waiting'];
const uptimeRanges = ['1h', '24h', '7d', '30d'];
const uptimeRangeWords = {'1h': '1 hour', '24h': '24 hours', '7d': '7 days', '30d': '30 days'};

/// One check: when, whether it was up, and its response time in milliseconds (none for containers, services, failures).
class Beat {
  final int t;
  final bool ok;
  final double? ms;
  const Beat(this.t, this.ok, this.ms);
  static Beat? tryParse(Object? v) {
    if (v is! List || v.length < 2 || v[0] is! int || v[1] is! bool) return null;
    return Beat(v[0] as int, v[1] as bool, v.length > 2 ? _num(v[2]) : null);
  }
}

/// The maintenance window a monitor is in (panel 7.9.50): not checked until [until], and no alerts.
class UptimeMaintInfo {
  final String id, title;
  final int until;
  const UptimeMaintInfo(this.id, this.title, this.until);
  static UptimeMaintInfo? tryParse(Object? v) {
    if (v is! Map) return null;
    final id = _s(v['id'], 12), until = v['until'] is num ? (v['until'] as num).toInt() : null;
    if (!RegExp(r'^[0-9a-f]{12}$').hasMatch(id) || until == null) return null;
    return UptimeMaintInfo(id, _s(v['title'], 60), until);
  }
}

class Monitor {
  final String id, name, kind, target, status, msg;
  final int? interval, last, since;
  final bool paused;
  final double? ms, up24, up7d, up30d, avg24, certLeft;
  final List<Beat> beats;
  final UptimeMaintInfo? maintenance; // panel 7.9.50; the panel then sends status "paused" for older apps
  const Monitor({required this.id, required this.name, required this.kind, required this.target, required this.status, this.msg = '',
      this.interval, this.last, this.since, this.paused = false, this.ms, this.up24, this.up7d, this.up30d, this.avg24, this.certLeft,
      this.beats = const [], this.maintenance});

  static Monitor? tryParse(Object? v) {
    if (v is! Map) return null;
    final id = _s(v['id'], 12);
    if (!RegExp(r'^[0-9a-f]{12}$').hasMatch(id)) return null;
    final st = _s(v['status'], 10);
    final b = v['beats'];
    return Monitor(
      id: id, name: _s(v['name'], 60), kind: uptimeKinds.containsKey(v['kind']) ? v['kind'] as String : '', target: _s(v['target'], 500),
      status: uptimeStatuses.contains(st) ? st : 'waiting', msg: _s(v['msg'], 300),
      interval: _int(v['interval']), last: _int(v['last']), since: _int(v['since']), paused: v['paused'] == true,
      ms: _num(v['ms']), up24: _pct(v['up24']), up7d: _pct(v['up7d']), up30d: _pct(v['up30d']), avg24: _num(v['avg24']),
      certLeft: _num(v['cert_left']),
      beats: b is List ? b.take(60).map(Beat.tryParse).whereType<Beat>().toList() : const [],
      maintenance: UptimeMaintInfo.tryParse(v['maintenance']),
    );
  }

  bool get inMaintenance => maintenance != null;

  static double? _pct(Object? v) {
    final n = _num(v);
    return n != null && n >= 0 && n <= 100 ? n : null;
  }

  String get kindWord => uptimeKinds[kind] ?? 'Monitor';
  bool get hasTimes => kind == 'http' || kind == 'tcp' || kind == 'ping';

  /// Up, Down, Failing (within its retries), Paused, Maintenance, Not checked yet.
  String get statusWord => inMaintenance ? 'Maintenance'
      : switch (status) { 'up' => 'Up', 'down' => 'Down', 'pending' => 'Failing', 'paused' => 'Paused', _ => 'Not checked yet' };

  /// ok | bad | warn | info | muted
  String get tone => inMaintenance ? 'info' : switch (status) { 'up' => 'ok', 'down' => 'bad', 'pending' => 'warn', _ => 'muted' };

  /// The 24-hour uptime's colour: 99 % and over ok, 95 % and over warn, below that bad.
  String get uptimeTone => up24 == null ? 'muted' : up24! >= 99 ? 'ok' : up24! >= 95 ? 'warn' : 'bad';

  /// The certificate's days left in words, or '' when there is none to show.
  String get certWords {
    final d = certLeft;
    if (kind != 'http' || d == null) return '';
    return d < 0 ? 'expired' : d.round() == 1 ? '1 day left' : '${d.round()} days left';
  }
}

String pctWords(double? v) => v == null ? '–' : v >= 99.995 ? '100 %' : '${v.toStringAsFixed(2)} %';
String msWords(double? v) => v == null ? '–' : v >= 1000 ? '${(v / 1000).toStringAsFixed(2)} s' : '${v.round()} ms';

class UptimeList {
  final List<Monitor> monitors;
  final Map<String, int> count;
  final int keepDays;
  const UptimeList(this.monitors, this.count, this.keepDays);

  static UptimeList? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['monitors'] is! List) return null;
    final c = d['count'];
    return UptimeList(
      (d['monitors'] as List).map(Monitor.tryParse).whereType<Monitor>().toList(),
      {for (final s in uptimeStatuses) s: c is Map && c[s] is int ? c[s] as int : 0},
      _int(d['keep_days']) ?? 30,
    );
  }

  /// Monitors in a maintenance window (the panel counts them as paused).
  int get inMaintenance => monitors.where((m) => m.inMaintenance).length;
  int get pausedOnly => math.max(0, (count['paused'] ?? 0) - inMaintenance);

  /// Down first, then failing, then the rest as the panel sends them (by name).
  List<Monitor> get ordered {
    int rank(Monitor m) => switch (m.status) { 'down' => 0, 'pending' => 1, _ => 2 };
    final l = [...monitors];
    l.sort((a, b) => rank(a).compareTo(rank(b)));
    return l;
  }
}

/// One bucket of a monitor's history: its start, how many checks, the share up (0 to 1), the average response time when up.
class UptimePoint {
  final int t, n;
  final double ok;
  final double? ms;
  const UptimePoint(this.t, this.n, this.ok, this.ms);
}

class UptimeHistory {
  final String range;
  final int step;
  final List<UptimePoint> points;
  const UptimeHistory(this.range, this.step, this.points);

  static UptimeHistory? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['points'] is! List) return null;
    final step = _int(d['step']);
    if (step == null || step < 1) return null;
    final pts = <UptimePoint>[];
    for (final p in (d['points'] as List).take(2000)) {
      if (p is! Map) continue;
      final t = _int(p['t']), n = _int(p['n']), ok = _num(p['ok']);
      if (t == null || n == null || ok == null || ok < 0 || ok > 1) continue;
      pts.add(UptimePoint(t, n, ok, _num(p['ms'])));
    }
    pts.sort((a, b) => a.t.compareTo(b.t));
    return UptimeHistory(uptimeRanges.contains(d['range']) ? d['range'] as String : '24h', step, pts);
  }

  int get checks => points.fold(0, (a, p) => a + p.n);
  int get failedBuckets => points.where((p) => p.ok < 1).length;
  double? get maxMs => points.map((p) => p.ms).whereType<double>().fold<double?>(null, (a, v) => a == null || v > a ? v : a);

  /// Runs of buckets with a time, broken where a bucket is missing or has no time (nothing up was recorded there).
  List<List<UptimePoint>> get segments {
    final out = <List<UptimePoint>>[];
    var cur = <UptimePoint>[];
    for (final p in points) {
      if (p.ms == null || (cur.isNotEmpty && p.t - cur.last.t > 2 * step)) {
        if (cur.isNotEmpty) out.add(cur);
        cur = [];
      }
      if (p.ms != null) cur.add(p);
    }
    if (cur.isNotEmpty) out.add(cur);
    return out;
  }
}

/// A maintenance window (panel 7.9.50, contract section 45): on now until [until], planned for [next], or over.
class UptimeWindow {
  final String id, title, kind, every;
  final bool all, active, over;
  final List<String> names, monitors;
  final int? start, end, until;
  final (int, int)? next;
  const UptimeWindow({required this.id, required this.title, this.kind = 'once', this.every = '', this.all = false, this.active = false,
      this.over = false, this.names = const [], this.monitors = const [], this.start, this.end, this.until, this.next});

  static UptimeWindow? tryParse(Object? v) {
    if (v is! Map) return null;
    final id = _s(v['id'], 12);
    if (!RegExp(r'^[0-9a-f]{12}$').hasMatch(id)) return null;
    final nx = v['next'];
    List<String> strs(Object? l, int n) => l is List ? [for (final x in l.take(50)) if (x is String) _s(x, n)] : const [];
    return UptimeWindow(
      id: id, title: _s(v['title'], 60), kind: v['kind'] == 'weekly' ? 'weekly' : 'once', every: _s(v['every'], 80),
      all: v['all'] == true, active: v['active'] == true, over: v['over'] == true,
      names: strs(v['names'], 60), monitors: strs(v['monitors'], 12),
      start: _int(v['start']), end: _int(v['end']), until: _int(v['until']),
      next: nx is List && nx.length == 2 && nx[0] is int && nx[1] is int ? (nx[0] as int, nx[1] as int) : null,
    );
  }

  String get forWhom => all ? 'all monitors' : names.isEmpty ? 'monitors since removed' : names.join(', ');
}

class UptimeWindows {
  final List<UptimeWindow> windows;
  final int max;
  final String tz;
  const UptimeWindows(this.windows, this.max, this.tz);
  static UptimeWindows? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['windows'] is! List) return null;
    return UptimeWindows((d['windows'] as List).take(50).map(UptimeWindow.tryParse).whereType<UptimeWindow>().toList(), _int(d['max']) ?? 50, _s(d['tz'], 10));
  }

  List<UptimeWindow> get current => windows.where((w) => !w.over).toList();
}

/// How long the phone may start a window for, in minutes (the panel allows 5 to 1440).
const uptimeMaintDurations = [(15, '15 min'), (30, '30 min'), (60, '1 hour'), (120, '2 hours'), (240, '4 hours'), (480, '8 hours'), (1440, 'a day')];

/// A notification about a monitor (panel 7.9.42): uptime_down, uptime_certificate.
bool isUptimeEvent(String type) => type == 'uptime_down' || type == 'uptime_certificate';
