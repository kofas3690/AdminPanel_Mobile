import 'containers.dart';
import 'models.dart';

/// Stacks (panel 6.89.0, contract section 36; app 0.51.0): Compose projects written in the web panel's Stacks editor.
/// For administrators on a full phone only (capabilities stacks_view and stack_actions). The compose file never comes to
/// the phone. Tolerant parsers: an odd value is left out, never invented.
final _nameRe = RegExp(r'^[a-z0-9][a-z0-9_-]{0,63}$');
final _idRe = RegExp(r'^[0-9a-f]{64}$');
final _iconRe = RegExp(r'^[a-z0-9][a-z0-9-]{0,79}$');
final _vpnRe = RegExp(r'^\d{1,3}(\.\d{1,3}){3}:\d{1,5}$');
final _jobRe = RegExp(r'^[0-9a-f]{8,32}$');
const stackActions = ['deploy', 'update', 'down'];
const stackTails = [100, 300, 1000];
const stackJobStates = ['running', 'done', 'failed'];

/// Every container event of the panel (6.84.0 alerts, 6.88.0 automatic updates) opens the Containers screen.
bool isContainerEvent(String type) => type.startsWith('container_');

String _s(Object? v, int n) => v is String ? (v.length > n ? v.substring(0, n) : v) : '';
int? _int(Object? v) => v is int ? v : null;

class StackService {
  final String service, image;
  final List<String> ports;
  final String? icon;
  const StackService(this.service, this.image, this.ports, this.icon);
}

/// One of its containers; its id opens the container's own screen.
class StackContainer {
  final String id, name, service, state, status, image, update;
  const StackContainer({required this.id, this.name = '', this.service = '', this.state = '', this.status = '', this.image = '', this.update = ''});
  bool get running => state == 'running';
  bool get hasUpdate => update == 'update' || update == 'downloaded';
  /// The row the container screen shows while its details load.
  ContainerRow get row => ContainerRow(id: id, name: name, image: image, state: containerStates.contains(state) ? state : '', update: update);
}

class StackRow {
  final String name, status, by;
  final int running, total, updates;
  final int? saved;
  final String? icon;
  final List<StackService> services;
  final List<StackContainer> containers;
  final List<String> vpn;
  final bool autoUpdate, autoUpdateHeld;
  const StackRow({required this.name, this.status = '', this.by = '', this.running = 0, this.total = 0, this.updates = 0, this.saved, this.icon,
      this.services = const [], this.containers = const [], this.vpn = const [], this.autoUpdate = false, this.autoUpdateHeld = false});

  static StackRow? tryParse(Object? j) {
    if (j is! Map) return null;
    final name = _s(j['name'], 64);
    if (!_nameRe.hasMatch(name)) return null;
    final ic = _s(j['icon'], 80);
    final cs = <StackContainer>[
      for (final c in (j['containers'] is List ? j['containers'] as List : const []).take(50))
        if (c is Map && _idRe.hasMatch(_s(c['id'], 64)))
          StackContainer(id: _s(c['id'], 64), name: _s(c['name'], 200), service: _s(c['service'], 80), status: _s(c['status'], 120), image: _s(c['image'], 300),
              state: containerStates.contains(_s(c['state'], 20)) ? _s(c['state'], 20) : '',
              update: containerUpdates.contains(_s(c['update'], 20)) ? _s(c['update'], 20) : ''),
    ];
    final svcs = <StackService>[
      for (final s in (j['services'] is List ? j['services'] as List : const []).take(50))
        if (s is Map && _s(s['service'], 80).isNotEmpty)
          StackService(_s(s['service'], 80), _s(s['image'], 300),
              [for (final p in (s['ports'] is List ? s['ports'] as List : const []).take(20)) if (p is String) _s(p, 80)],
              _iconRe.hasMatch(_s(s['icon'], 80)) ? _s(s['icon'], 80) : null),
    ];
    return StackRow(
      name: name, status: _s(j['status'], 80), by: _s(j['by'], 64), saved: _int(j['saved']), icon: _iconRe.hasMatch(ic) ? ic : null,
      running: _int(j['running']) ?? cs.where((c) => c.running).length, total: _int(j['containers_total']) ?? cs.length,
      updates: _int(j['updates']) ?? cs.where((c) => c.hasUpdate).length, services: svcs, containers: cs,
      vpn: [for (final v in (j['vpn'] is List ? j['vpn'] as List : const []).take(20)) if (v is String && _vpnRe.hasMatch(v)) v],
      autoUpdate: j['auto_update'] == true, autoUpdateHeld: j['auto_update_held'] == true,
    );
  }

  /// Nothing of it is in Docker: never deployed, or taken down.
  bool get down => total == 0;
  bool get allRunning => total > 0 && running == total;

  String get word => down ? 'Not deployed' : allRunning ? 'Running' : running == 0 ? 'Stopped' : '$running of $total running';
  /// ok | warn | bad | muted
  String get tone => down ? 'muted' : allRunning ? 'ok' : running == 0 ? 'bad' : 'warn';
}

class StackList {
  final bool installed, compose;
  final List<StackRow> stacks;
  const StackList({this.installed = false, this.compose = false, this.stacks = const []});

  static StackList? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['installed'] is! bool || d['stacks'] is! List) return null;
    return StackList(installed: d['installed'] as bool, compose: d['compose'] != false,
        stacks: [for (final x in (d['stacks'] as List).take(200)) if (StackRow.tryParse(x) case final r?) r]);
  }

  int get countUpdates => stacks.fold(0, (n, s) => n + s.updates);

  String get headline {
    if (!installed) return 'Docker is not installed on this server';
    if (stacks.isEmpty) return 'No stacks yet';
    final up = stacks.where((s) => !s.down).length;
    return '${stacks.length} ${stacks.length == 1 ? 'stack' : 'stacks'}, $up deployed${countUpdates > 0 ? ', $countUpdates newer ${countUpdates == 1 ? 'image' : 'images'}' : ''}';
  }
}

/// One line of a stack's log: "app-1  | 2026-12-02T10:00:00.1Z text" -> service app-1, Docker's time, the text.
class StackLogLine {
  final String service;
  final LogLine line;
  const StackLogLine(this.service, this.line);
  static final _re = RegExp(r'^(\S+)\s+\|\s?(.*)$');
  factory StackLogLine.parse(String l) {
    final m = _re.firstMatch(l);
    return m == null ? StackLogLine('', LogLine.parse(l)) : StackLogLine(m.group(1)!, LogLine.parse(m.group(2)!));
  }
  String get key => '$service|${line.time}|${line.text}';
}

class StackLog {
  final List<StackLogLine> lines;
  final bool truncated;
  final int now;
  const StackLog(this.lines, this.truncated, this.now);
  static StackLog? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['lines'] is! List) return null;
    return StackLog([for (final l in (d['lines'] as List).take(2000)) if (l is String) StackLogLine.parse(_s(l, 4000))], d['truncated'] == true, _int(d['now']) ?? 0);
  }
}

/// Following a stack's log: the services' lines are not in one order, so a later answer's line is new when the same line
/// (service, time and text) is not among the last ones shown already.
List<StackLogLine> newerStackLines(List<StackLogLine> have, List<StackLogLine> got) {
  final seen = {for (final l in have.length > 2000 ? have.sublist(have.length - 2000) : have) l.key};
  return got.where((l) => !seen.contains(l.key)).toList();
}

/// The answer to an action: the job to follow.
class StackActed {
  final String action, job;
  const StackActed(this.action, this.job);
  static StackActed? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null) return null;
    final a = _s(d['action'], 10), j = _s(d['job'], 32);
    return stackActions.contains(a) && _jobRe.hasMatch(j) ? StackActed(a, j) : null;
  }
}

class StackJob {
  final String id, title, status, error;
  final List<String> lines;
  const StackJob({required this.id, this.title = '', this.status = '', this.error = '', this.lines = const []});
  static StackJob? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null) return null;
    final id = _s(d['id'], 32), st = _s(d['status'], 10);
    if (!_jobRe.hasMatch(id) || !stackJobStates.contains(st)) return null;
    return StackJob(id: id, title: _s(d['title'], 200), status: st, error: _s(d['error'], 300),
        lines: [for (final l in (d['lines'] is List ? d['lines'] as List : const []).take(60)) if (l is String) _s(l, 400)]);
  }
  bool get running => status == 'running';
  bool get ok => status == 'done';
}
