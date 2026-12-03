import 'models.dart';

/// Container and stack backups (panel 6.95.0, contract section 39; app 0.54.0): the backups of one container or stack, the
/// state of the schedule set on the web's Backups page, Back up now and Put back. For administrators on a full phone only
/// (capability container_backups). Tolerant parsers: an odd value is left out, never invented.
final _fileRe = RegExp(r'^adminpanel-ctr--(container|stack)--([A-Za-z0-9][A-Za-z0-9_.-]{0,63})--(\d{8})-(\d{6})\.tar\.gz$');
final _jobRe = RegExp(r'^[0-9a-f]{8,32}$');
const cbackupKinds = ['container', 'stack'];
const cbackupJobStates = ['running', 'done', 'failed'];
const dayNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

String _s(Object? v, int n) => v is String ? (v.length > n ? v.substring(0, n) : v) : '';
int? _int(Object? v) => v is int ? v : null;

class CBackup {
  final String file, kind, name;
  final int when, size;
  const CBackup(this.file, this.kind, this.name, this.when, this.size);

  /// Only a file name the panel itself makes, whose kind and name agree with the row.
  static CBackup? tryParse(Object? v) {
    if (v is! Map) return null;
    final f = _s(v['file'], 200), m = _fileRe.firstMatch(f);
    final when = _int(v['when']), size = _int(v['size']);
    if (m == null || when == null || size == null || size < 0) return null;
    if (v['kind'] != m.group(1) || v['name'] != m.group(2)) return null;
    return CBackup(f, m.group(1)!, m.group(2)!, when, size);
  }
}

/// One result of the schedule (the web's Backups page, 6.94.0).
class CBackupResult {
  final int t, size;
  final String kind, name, why;
  final bool ok;
  const CBackupResult(this.t, this.kind, this.name, this.ok, this.why, this.size);
  static CBackupResult? tryParse(Object? v) {
    if (v is! Map) return null;
    final t = _int(v['t']), k = v['kind'], n = _s(v['name'], 64);
    if (t == null || !cbackupKinds.contains(k) || n.isEmpty || v['ok'] is! bool) return null;
    return CBackupResult(t, k as String, n, v['ok'] as bool, _s(v['why'], 300), _int(v['size']) ?? 0);
  }
}

class CBackupSchedule {
  final bool enabled, stop;
  final String time;
  final List<int> days;
  final int keep;
  final bool? chosen; // only when one container or stack was asked for
  const CBackupSchedule({this.enabled = false, this.stop = true, this.time = '', this.days = const [], this.keep = 10, this.chosen});

  /// "Mon to Fri at 02:30", "Every day at 02:30"
  String get words {
    if (days.length == 7) return 'Every day at $time';
    if (days.isEmpty) return 'No day chosen';
    return '${days.map((d) => dayNames[d]).join(', ')} at $time';
  }

  static CBackupSchedule tryParse(Object? v) {
    if (v is! Map) return const CBackupSchedule();
    final t = _s(v['time'], 5);
    final days = [for (final d in (v['days'] is List ? v['days'] as List : const [])) if (d is int && d >= 0 && d <= 6) d];
    final keep = _int(v['keep']);
    return CBackupSchedule(enabled: v['enabled'] == true, stop: v['stop'] != false, time: RegExp(r'^\d\d:\d\d$').hasMatch(t) ? t : '',
        days: days.toSet().toList()..sort(), keep: keep != null && keep >= 1 && keep <= 60 ? keep : 10, chosen: v['chosen'] is bool ? v['chosen'] as bool : null);
  }
}

class CBackupOverview {
  final bool connected, running;
  final List<CBackup> backups;
  final CBackupSchedule schedule;
  final List<CBackupResult> last;
  final String failedWhy; // why the last scheduled backup of this one failed, or ''
  const CBackupOverview({this.connected = false, this.running = false, this.backups = const [], this.schedule = const CBackupSchedule(),
      this.last = const [], this.failedWhy = ''});

  static CBackupOverview? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['backups'] is! List) return null;
    final rows = [for (final b in (d['backups'] as List).take(100)) CBackup.tryParse(b)].whereType<CBackup>().toList()
      ..sort((a, b) => b.when.compareTo(a.when));
    final last = [for (final r in (d['last'] is List ? d['last'] as List : const []).take(20)) CBackupResult.tryParse(r)].whereType<CBackupResult>().toList();
    final failed = d['failed'] is List && (d['failed'] as List).isNotEmpty && (d['failed'] as List).first is Map ? (d['failed'] as List).first as Map : null;
    return CBackupOverview(connected: d['connected'] == true, running: d['running'] == true, backups: rows,
        schedule: CBackupSchedule.tryParse(d['schedule']), last: last, failedWhy: failed == null ? '' : _s(failed['why'], 300));
  }
}

class CBackupJob {
  final String id, title, status, error, file;
  final int size;
  final List<String> lines;
  const CBackupJob({required this.id, this.title = '', this.status = '', this.error = '', this.lines = const [], this.file = '', this.size = 0});
  bool get running => status == 'running';
  bool get ok => status == 'done';

  static CBackupJob? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null) return null;
    final id = _s(d['id'], 32), st = _s(d['status'], 10);
    if (!_jobRe.hasMatch(id) || !cbackupJobStates.contains(st)) return null;
    final r = d['result'];
    final f = r is Map ? _s(r['file'], 200) : '';
    return CBackupJob(id: id, title: _s(d['title'], 200), status: st, error: _s(d['error'], 300),
        lines: [for (final l in (d['lines'] is List ? d['lines'] as List : const []).take(60)) if (l is String) _s(l, 400)],
        file: _fileRe.hasMatch(f) ? f : '', size: r is Map ? (_int(r['size']) ?? 0) : 0);
  }
}

/// The job id from the answer to Back up now or Put back.
String? cbackupJobId(Object? json) {
  final j = envelopeData(json)?['job'];
  return j is String && _jobRe.hasMatch(j) ? j : null;
}
