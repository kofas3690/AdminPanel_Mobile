import 'models.dart';

/// The copy to another server (panel 7.0.0, contract section 40; app 0.55.0): where the backups go, whether that server's
/// key is trusted, the last copies and their result, and Copy now. For administrators on a full phone only (capability
/// offsite). Setting it up stays in the web panel. Tolerant parsers: an odd value is left out, never invented.
final _jobRe = RegExp(r'^[0-9a-f]{8,32}$');
final _fpRe = RegExp(r'^SHA256:[A-Za-z0-9+/]{43}$');
const offsiteJobStates = ['running', 'done', 'failed'];

String _s(Object? v, int n) => v is String ? (v.length > n ? v.substring(0, n) : v) : '';
int _n(Object? v) => v is int && v >= 0 ? v : 0;

/// One copy: from the history, the last one, or a job's result.
class OffsiteCopy {
  final int t, secs, sentFiles, sentBytes, deleted, totalBytes, files;
  final String by, error;
  final bool ok;
  const OffsiteCopy({required this.t, this.secs = 0, this.by = '', required this.ok, this.sentFiles = 0, this.sentBytes = 0, this.deleted = 0,
      this.totalBytes = 0, this.files = 0, this.error = ''});

  /// "2 files sent (1.4 GB), 1 removed there, in 1 min 35 s"
  String get words {
    final f = sentFiles == 1 ? '1 file sent' : '$sentFiles files sent';
    final parts = [sentFiles > 0 ? '$f (${formatBytes(sentBytes)})' : 'Nothing new to send', if (deleted > 0) '$deleted removed there'];
    final d = secs >= 60 ? '${secs ~/ 60} min ${secs % 60} s' : '$secs s';
    return '${parts.join(', ')}, in $d';
  }

  /// "the daily copy" or "boss"
  String get who => by == 'system' ? 'the daily copy' : by;

  static OffsiteCopy? tryParse(Object? v) {
    if (v is! Map || v['t'] is! int || (v['t'] as int) <= 0 || v['ok'] is! bool) return null;
    return OffsiteCopy(t: v['t'] as int, secs: _n(v['secs']), by: _s(v['by'], 64), ok: v['ok'] as bool, sentFiles: _n(v['sent_files']),
        sentBytes: _n(v['sent_bytes']), deleted: _n(v['deleted']), totalBytes: _n(v['total_bytes']), files: _n(v['files']), error: _s(v['error'], 400));
  }
}

class OffsiteOverview {
  final bool setUp, enabled, mirror, stale, running, rsync;
  final String host, user, path, keyType, fingerprint;
  final int port, hour, bwlimitKb, lastOk;
  final OffsiteCopy? last;
  final List<OffsiteCopy> history;
  const OffsiteOverview({this.setUp = false, this.enabled = false, this.mirror = false, this.stale = false, this.running = false, this.rsync = true,
      this.host = '', this.user = '', this.path = '', this.keyType = '', this.fingerprint = '', this.port = 22, this.hour = 4, this.bwlimitKb = 0,
      this.lastOk = 0, this.last, this.history = const []});

  /// "bk@backup.example.com:web1", with the port when it is not 22
  String get where {
    if (host.isEmpty) return '';
    final h = host.contains(':') ? '[$host]' : host;
    return '${user.isEmpty ? '' : '$user@'}$h${port == 22 ? '' : ':$port'}${path.isEmpty ? '' : ' in $path'}';
  }

  /// "Every day at 04:00"
  String get schedule => enabled ? 'Every day at ${hour.toString().padLeft(2, '0')}:00' : 'The daily copy is off';

  /// The newest copy failed.
  bool get failing => last != null && !last!.ok;

  static OffsiteOverview? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['set_up'] is! bool || d['history'] is! List) return null;
    final tr = d['trusted'] is Map ? d['trusted'] as Map : null;
    final fp = tr == null ? '' : _s(tr['fingerprint'], 60);
    final hour = d['hour'] is int && (d['hour'] as int) >= 0 && (d['hour'] as int) <= 23 ? d['hour'] as int : 4;
    final port = d['port'] is int && (d['port'] as int) >= 1 && (d['port'] as int) <= 65535 ? d['port'] as int : 22;
    final hist = [for (final h in (d['history'] as List).take(10)) OffsiteCopy.tryParse(h)].whereType<OffsiteCopy>().toList()
      ..sort((a, b) => b.t.compareTo(a.t));
    return OffsiteOverview(setUp: d['set_up'] == true, enabled: d['enabled'] == true, mirror: d['mirror'] == true, stale: d['stale'] == true,
        running: d['running'] == true, rsync: d['rsync'] != false, host: _s(d['host'], 253), user: _s(d['user'], 32), path: _s(d['path'], 200),
        keyType: tr == null ? '' : _s(tr['key_type'], 20), fingerprint: _fpRe.hasMatch(fp) ? fp : '', port: port, hour: hour, bwlimitKb: _n(d['bwlimit_kb']),
        lastOk: _n(d['last_ok']), last: OffsiteCopy.tryParse(d['last']), history: hist);
  }
}

class OffsiteJob {
  final String id, title, status, error;
  final List<String> lines;
  final OffsiteCopy? result;
  const OffsiteJob({required this.id, this.title = '', this.status = '', this.error = '', this.lines = const [], this.result});
  bool get running => status == 'running';
  bool get ok => status == 'done';

  static OffsiteJob? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null) return null;
    final id = _s(d['id'], 32), st = _s(d['status'], 10);
    if (!_jobRe.hasMatch(id) || !offsiteJobStates.contains(st)) return null;
    return OffsiteJob(id: id, title: _s(d['title'], 200), status: st, error: _s(d['error'], 400),
        lines: [for (final l in (d['lines'] is List ? d['lines'] as List : const []).take(60)) if (l is String) _s(l, 400)],
        result: OffsiteCopy.tryParse(d['result']));
  }
}

/// The job id from the answer to Copy now.
String? offsiteJobId(Object? json) {
  final j = envelopeData(json)?['job'];
  return j is String && _jobRe.hasMatch(j) ? j : null;
}
