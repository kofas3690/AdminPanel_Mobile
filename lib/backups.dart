import 'dart:math';
import 'models.dart';

/// Backup management (panel 6.7.0, contract section 12). Everything is tolerant: a missing or odd field is
/// "unknown", never a made-up value, and anything the app does not understand cannot start a backup.
int? _i(Object? v) => v is num && v.isFinite ? v.toInt() : null;
String? _s(Object? v) => v is String && v.isNotEmpty ? v : null;
bool _b(Object? v) => v == true;

const maxBackupRows = 100; // the panel sends at most 50; this only bounds a misbehaving server

/// A fresh key for one action. 8 to 64 letters, digits, dots, dashes, underscores (what the panel accepts).
/// The same key is re-sent when the connection drops, so the panel can answer "already done" instead of starting twice.
String newIdempotencyKey([Random? rng]) {
  final r = rng ?? Random.secure();
  const hex = '0123456789abcdef';
  return 'ap-${List.generate(24, (_) => hex[r.nextInt(16)]).join()}';
}

String fmtDuration(int? s) {
  if (s == null || s < 0) return 'unknown';
  if (s < 60) return '$s s';
  if (s < 3600) return '${s ~/ 60} min ${s % 60} s';
  return '${s ~/ 3600} h ${(s % 3600) ~/ 60} min';
}

/// "Every day at 02:00", "Every week at 02:00" or "Off".
String scheduleText(String schedule, int? hour) {
  final at = hour == null ? '' : ' at ${hour.toString().padLeft(2, '0')}:00';
  switch (schedule) {
    case 'daily':
      return 'Every day$at';
    case 'weekly':
      return 'Every week$at';
    case 'off':
      return 'Off';
    default:
      return schedule.isEmpty ? 'Unknown' : schedule;
  }
}

/// What the latest check of a copy found (panel 6.33.0 and 6.34.0, contract section 23): when, and whether it was fine.
class CopyCheck {
  final int t; // Unix seconds on the panel's clock
  final bool ok;
  const CopyCheck(this.t, this.ok);

  static CopyCheck? tryParse(Object? j) {
    if (j is! Map) return null;
    final t = _i(j['t']);
    final ok = j['ok'];
    if (t == null || t <= 0 || ok is! bool) return null; // never invent a result
    return CopyCheck(t, ok);
  }
}

/// The answer to "check this copy": fine (with the number of items read) or damaged (with the reason). A damaged copy is an answer.
class CheckResult {
  final String name;
  final bool ok;
  final int? entries, checkedT;
  final String? error;
  const CheckResult({required this.name, required this.ok, this.entries, this.checkedT, this.error});

  static CheckResult? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null) return null;
    final name = _s(d['name']);
    final ok = d['ok'];
    if (name == null || ok is! bool) return null;
    return CheckResult(name: name, ok: ok, entries: _i(d['entries']), checkedT: _i(d['checked_t']), error: _s(d['error']));
  }
}

class DeleteResult {
  final String deleted;
  final int remaining;
  const DeleteResult({required this.deleted, required this.remaining});

  static DeleteResult? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null) return null;
    final name = _s(d['deleted']);
    final left = _i(d['remaining']);
    if (name == null || left == null) return null;
    return DeleteResult(deleted: name, remaining: left);
  }
}

class BackupRun {
  final int t; // Unix seconds on the panel's clock: when it finished
  final int ageSeconds;
  final bool ok, cancelled, available; // available: the copy still exists on the destination
  final String? name, error, warning, destination;
  final int? size, started, seconds, pruned;
  final CopyCheck? checked; // the latest check of this copy; null when it was never checked (or the panel is older than 6.33.0)
  const BackupRun({
    required this.t, required this.ageSeconds, required this.ok, this.cancelled = false, this.available = false,
    this.name, this.error, this.warning, this.destination, this.size, this.started, this.seconds, this.pruned, this.checked,
  });

  static BackupRun? tryParse(Object? j) {
    if (j is! Map) return null;
    final t = _i(j['t']);
    if (t == null) return null;
    return BackupRun(
      t: t, ageSeconds: _i(j['age_seconds']) ?? 0, ok: _b(j['ok']), cancelled: _b(j['cancelled']), available: _b(j['available']),
      name: _s(j['name']), error: _s(j['error']), warning: _s(j['warning']), destination: _s(j['destination']),
      size: _i(j['size']), started: _i(j['started']), seconds: _i(j['seconds']), pruned: _i(j['pruned']),
      checked: CopyCheck.tryParse(j['checked']),
    );
  }

  String get outcome => cancelled ? 'Cancelled' : ok ? 'Succeeded' : 'Failed';
}

class BackupHealth {
  final String level; // ok | warning | critical | off
  final String title, detail;
  const BackupHealth(this.level, this.title, this.detail);
}

class BackupConfig {
  final String schedule;
  final int? hour, keep;
  final List<String> sources;
  final String destinationLabel;
  final bool destinationReady;
  final List<String> leftOutStandard, leftOutChosen; // folder names every backup skips; full paths the administrator chose to skip (panel 6.29.0)
  const BackupConfig({this.schedule = 'off', this.hour, this.keep, this.sources = const [], this.destinationLabel = '', this.destinationReady = false,
      this.leftOutStandard = const [], this.leftOutChosen = const []});
  bool get hasLeftOut => leftOutStandard.isNotEmpty || leftOutChosen.isNotEmpty;
}

/// The size of one successful copy, for the size trend.
class SizePoint {
  final int t, size;
  const SizePoint(this.t, this.size);
}

/// Is the newest copy much bigger than usual? (panel 6.29.0: at least twice the median of the earlier ones and 50 MB more)
class SizeGrowth {
  final int newest, typical;
  final double? ratio;
  final bool jumped;
  const SizeGrowth({required this.newest, required this.typical, this.ratio, this.jumped = false});
}

class BackupOverview {
  final String state; // idle | starting | running (anything else is treated as busy-unknown and cannot be started)
  final bool enabled, canRun;
  final String? blockedReason;
  final BackupConfig config;
  final int? runningSince, elapsedSeconds, partialBytes;
  final BackupRun? last, lastSuccess;
  final BackupHealth health;
  final int copiesCount, copiesBytes;
  final int? newestT, oldestT, diskFree, diskTotal;
  final int keep;
  final bool removesOldest;
  final List<SizePoint> trend; // the last successful copies, oldest first; empty from a panel older than 6.29.0
  final SizeGrowth? growth;

  const BackupOverview({
    required this.state, this.enabled = false, this.canRun = false, this.blockedReason, this.config = const BackupConfig(),
    this.runningSince, this.elapsedSeconds, this.partialBytes, this.last, this.lastSuccess,
    this.health = const BackupHealth('warning', 'Backup status unknown', ''),
    this.copiesCount = 0, this.copiesBytes = 0, this.newestT, this.oldestT, this.diskFree, this.diskTotal,
    this.keep = 0, this.removesOldest = false, this.trend = const [], this.growth,
  });

  bool get busy => state != 'idle';
  bool get running => state == 'running';

  static BackupOverview? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['state'] is! String) return null;
    final c = d['config'] is Map ? d['config'] as Map : const {};
    final dest = c['destination'] is Map ? c['destination'] as Map : const {};
    final src = c['sources'] is List ? c['sources'] as List : const [];
    final run = d['running'] is Map ? d['running'] as Map : null;
    final h = d['health'] is Map ? d['health'] as Map : const {};
    final cp = d['copies'] is Map ? d['copies'] as Map : const {};
    final rt = d['retention'] is Map ? d['retention'] as Map : const {};
    final state = d['state'] as String;
    final lo = c['left_out'] is Map ? c['left_out'] as Map : const {};
    List<String> names(Object? v) => v is List ? [for (final x in v) if (x is String && x.isNotEmpty) x].take(60).toList() : const [];
    final st = d['size_trend'] is Map ? d['size_trend'] as Map : const {};
    final pts = <SizePoint>[];
    for (final e in st['points'] is List ? st['points'] as List : const []) {
      final size = e is Map ? _i(e['size']) : null;
      if (size != null && size > 0) pts.add(SizePoint(_i((e as Map)['t']) ?? 0, size));
      if (pts.length >= 20) break; // the panel sends ten; this only bounds a misbehaving server
    }
    final g = st['growth'] is Map ? st['growth'] as Map : null;
    final newest = g == null ? null : _i(g['newest']);
    final typical = g == null ? null : _i(g['typical']);
    final ratio = g != null && g['ratio'] is num && (g['ratio'] as num).isFinite ? (g['ratio'] as num).toDouble() : null;
    return BackupOverview(
      state: state,
      enabled: _b(d['enabled']),
      canRun: _b(d['can_run']) && state == 'idle', // never start unless the panel says it is safe AND nothing is running
      blockedReason: _s(d['run_blocked_reason']),
      config: BackupConfig(
        schedule: _s(c['schedule']) ?? 'off', hour: _i(c['hour']), keep: _i(c['keep']),
        sources: [for (final s in src) if (s is String) s],
        destinationLabel: _s(dest['label']) ?? '', destinationReady: _b(dest['ready']),
        leftOutStandard: names(lo['standard']), leftOutChosen: names(lo['chosen']),
      ),
      runningSince: run == null ? null : _i(run['since']),
      elapsedSeconds: run == null ? null : _i(run['elapsed_seconds']),
      partialBytes: run == null ? null : _i(run['partial_bytes']),
      last: BackupRun.tryParse(d['last']),
      lastSuccess: BackupRun.tryParse(d['last_success']),
      health: BackupHealth(_s(h['level']) ?? 'warning', _s(h['title']) ?? 'Backup status unknown', _s(h['detail']) ?? ''),
      copiesCount: _i(cp['count']) ?? 0, copiesBytes: _i(cp['bytes']) ?? 0,
      newestT: _i(cp['newest_t']), oldestT: _i(cp['oldest_t']),
      diskFree: _i(cp['disk_free_bytes']), diskTotal: _i(cp['disk_total_bytes']),
      keep: _i(rt['keep']) ?? 0, removesOldest: _b(rt['next_run_removes_oldest']),
      trend: pts,
      growth: newest == null || typical == null ? null : SizeGrowth(newest: newest, typical: typical, ratio: ratio, jumped: g!['jumped'] == true),
    );
  }
}

class BackupHistory {
  final List<BackupRun> items;
  final int count;
  const BackupHistory(this.items, this.count);

  static BackupHistory? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['items'] is! List) return null;
    final out = <BackupRun>[];
    for (final e in d['items'] as List) {
      final r = BackupRun.tryParse(e);
      if (r != null) out.add(r);
      if (out.length >= maxBackupRows) break;
    }
    return BackupHistory(out, _i(d['count']) ?? out.length);
  }
}
