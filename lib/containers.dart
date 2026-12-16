import 'dart:convert';
import 'dart:typed_data';
import 'models.dart';

/// Docker containers (panel 6.79.0, contract section 35; app 0.49.0). Tolerant parsers: an odd value is left out, never
/// invented, and a row without a proper id is dropped.
final _idRe = RegExp(r'^[0-9a-f]{64}$');
final _iconRe = RegExp(r'^[a-z0-9][a-z0-9-]{0,79}$');
const containerStates = ['running', 'exited', 'created', 'paused', 'restarting', 'dead', 'removing'];
const containerHealth = ['healthy', 'unhealthy', 'starting'];
const containerActions = ['start', 'stop', 'restart'];
const containerTails = [100, 300, 1000];
const containerUpdates = ['update', 'downloaded', 'current', 'unknown', 'pinned', 'local']; // panel 6.80.0
final _vpnRe = RegExp(r'^\d{1,3}(\.\d{1,3}){3}:\d{1,5}$');

/// The event the panel sends for a container whose image has a newer version (panel 6.80.0); it opens the Containers screen.
bool isImageUpdateEvent(String type) => type == 'image_update';

/// What to do about a newer image, in words. [canRecreate]: this phone can Recreate it (panel 7.9.28, administrators).
String updateHint(String status, {String project = '', bool canRecreate = false, bool blocked = false}) {
  final how = project.isNotEmpty
      ? 'Update its stack ($project) on the Stacks screen or the web panel'
      : blocked ? 'It has to be recreated on the command line (see below)'
      : canRecreate ? 'Recreate it below' : 'Recreate it on the web panel (its page, Recreate)';
  return status == 'downloaded'
      ? 'A newer version of its image is downloaded already, but it still runs the old one. $how.'
      : 'Its registry has a newer version of its image. $how to get it.';
}

String _s(Object? v, int n) => v is String ? (v.length > n ? v.substring(0, n) : v) : '';
int? _int(Object? v) => v is int ? v : null;
double? _num(Object? v) => v is num ? v.toDouble() : null;

/// A web address to open one of a container's published ports at (panel 7.9.25, as the web panel's Open buttons).
/// [host] empty: the address this phone reaches the panel at (the port is published on all addresses).
class OpenLink {
  final int port;
  final String host, scheme;
  final bool vpn;
  const OpenLink(this.port, this.host, this.scheme, this.vpn);

  static final _hostRe = RegExp(r'^[0-9a-fA-F:.]{0,60}$');
  static List<OpenLink> parse(Object? v) => v is List
      ? [
          for (final x in v.take(20))
            if (x is Map && x['port'] is int && (x['port'] as int) > 0 && (x['port'] as int) < 65536 &&
                x['host'] is String && _hostRe.hasMatch(x['host'] as String) && (x['scheme'] == 'http' || x['scheme'] == 'https'))
              OpenLink(x['port'] as int, x['host'] as String, x['scheme'] as String, x['vpn'] == true)
        ]
      : const [];

  /// The address: its own host, or the panel's ([panelHost] is "name:port" or "address:port", as the phone pairs it).
  Uri uri(String panelHost) {
    var h = host.isNotEmpty ? host : Uri.parse('https://$panelHost').host;
    if (h.contains(':') && !h.startsWith('[')) h = '[$h]';
    return Uri.parse('$scheme://$h:$port/');
  }

  String get label => 'Open $port${vpn ? ' (VPN)' : ''}';
}

/// When a container runs on a schedule (panel 7.9.24; on the phone since panel 7.9.27). Times are systemd's own words,
/// such as "Mon 2026-12-14 03:00:00 UTC"; empty when there is none.
class ContainerSchedule {
  final String calendar, next, last;
  final bool? lastOk; // null before the first run
  final bool running, on;
  final int? exitCode;
  // panel 7.9.37 (the web's Time limit and retries, 7.9.34): minutes (0: none), tries after a failed run, minutes between
  // them, whether the last run was stopped by its time limit, and when a booked retry starts (systemd's words, or empty)
  final int timeout, retries, retryWait;
  final bool timedOut;
  final String retryAt;
  const ContainerSchedule(this.calendar, {this.next = '', this.last = '', this.lastOk, this.running = false, this.on = true, this.exitCode,
      this.timeout = 0, this.retries = 0, this.retryWait = 0, this.timedOut = false, this.retryAt = ''});

  static ContainerSchedule? tryParse(Object? j) {
    if (j is! Map) return null;
    final cal = _s(j['calendar'], 100).trim();
    if (cal.isEmpty) return null;
    final lo = j['last_ok'];
    int n(Object? v, int hi) => v is int && v >= 0 && v <= hi ? v : 0;
    final retries = n(j['retries'], 3);
    return ContainerSchedule(cal, next: _s(j['next'], 60), last: _s(j['last'], 60), lastOk: lo is bool ? lo : null,
        running: j['running'] == true, on: j['on'] != false, exitCode: _int(j['exit_code']),
        timeout: n(j['timeout'], 1440), retries: retries, retryWait: retries > 0 ? n(j['retry_wait'], 120) : 0,
        timedOut: j['timed_out'] == true && lo == false, retryAt: retries > 0 ? _s(j['retry_at'], 60) : '');
  }

  /// "30 min", "2 h", "1 h 30 min", or "none".
  String get timeoutWords => timeout == 0 ? 'none' : minutesWords(timeout);

  /// "2 tries, 5 min apart", "1 try, 5 min after", or "none".
  String get retriesWords => retries == 0
      ? 'none'
      : retries == 1
          ? '1 try, ${minutesWords(retryWait)} after a failed run'
          : '$retries tries, ${minutesWords(retryWait)} apart';

  /// "every day at 03:00" for the usual shapes the Run form makes, else systemd's own words.
  String get words => scheduleWords(calendar);

  /// How the last run ended, in words, or empty before the first run.
  String get lastWords {
    if (last.isEmpty) return '';
    final how = lastOk == null ? '' : lastOk! ? ' (ok)' : timedOut ? ' (timed out: stopped, it took too long)' : exitCode != null ? ' (failed, exit code $exitCode)' : ' (failed)';
    return '$last$how';
  }
}

/// Minutes in words: "45 min", "2 h", "1 h 30 min", "1 day".
String minutesWords(int m) {
  if (m < 60) return '$m min';
  if (m == 1440) return '1 day';
  final h = m ~/ 60, r = m % 60;
  return r == 0 ? '$h h' : '$h h $r min';
}

/// The choices the web's Run form offers (7.9.34): time limits in minutes (0: none), and minutes between retries.
const jobTimeouts = [0, 5, 15, 30, 60, 120, 240, 480, 1440];
const jobRetryWaits = [1, 5, 15, 30, 60, 120];

/// A systemd calendar time in words, for the shapes the panel's Run form makes; anything else as it is.
String scheduleWords(String cal) {
  final c = cal.trim();
  final daily = RegExp(r'^\*-\*-\* (\d\d):(\d\d):00$').firstMatch(c);
  if (daily != null) return 'every day at ${daily.group(1)}:${daily.group(2)}';
  final hourly = RegExp(r'^\*-\*-\* \*:(\d\d):00$').firstMatch(c);
  if (hourly != null) return hourly.group(1) == '00' ? 'every hour' : 'every hour at :${hourly.group(1)}';
  const days = {'Mon': 'Monday', 'Tue': 'Tuesday', 'Wed': 'Wednesday', 'Thu': 'Thursday', 'Fri': 'Friday', 'Sat': 'Saturday', 'Sun': 'Sunday'};
  final weekly = RegExp(r'^(Mon|Tue|Wed|Thu|Fri|Sat|Sun) \*-\*-\* (\d\d):(\d\d):00$').firstMatch(c);
  if (weekly != null) return 'every ${days[weekly.group(1)]} at ${weekly.group(2)}:${weekly.group(3)}';
  return c;
}

/// What the phone may send as a schedule: the panel's own rule (systemd checks the time itself).
final scheduleRe = RegExp(r'^[A-Za-z0-9*:,./~ -]{1,100}$');

/// One container in the list.
class ContainerRow {
  final String id, name, image, state, status, health, project, ports;
  final String? icon; // the app's logo, by name
  final double? cpu, memPct; // only when the list was asked with stats
  final String mem;
  final int? pids;
  final String update; // panel 6.80.0: update, downloaded, current, unknown, pinned, local, or empty
  final List<String> vpn; // panel 6.82.0: "10.77.0.130:3001" for each port passed on from Quick VPN
  final List<OpenLink> open; // panel 7.9.25: its Open buttons, while it runs
  final ContainerSchedule? schedule; // panel 7.9.27: when it runs on a schedule
  const ContainerRow({required this.id, this.name = '', this.image = '', this.state = '', this.status = '', this.health = '', this.project = '',
      this.ports = '', this.icon, this.cpu, this.memPct, this.mem = '', this.pids, this.update = '', this.vpn = const [], this.open = const [], this.schedule});

  static ContainerRow? tryParse(Object? j) {
    if (j is! Map) return null;
    final id = _s(j['id'], 64);
    if (!_idRe.hasMatch(id)) return null;
    final st = _s(j['state'], 20), h = _s(j['health'], 20), ic = _s(j['icon'], 80);
    return ContainerRow(
      id: id, name: _s(j['name'], 200), image: _s(j['image'], 300), status: _s(j['status'], 120), project: _s(j['project'], 100),
      ports: _s(j['ports'], 400),
      state: containerStates.contains(st) ? st : '', health: containerHealth.contains(h) ? h : '',
      icon: _iconRe.hasMatch(ic) ? ic : null,
      cpu: _num(j['cpu']), memPct: _num(j['mem_pct']), mem: _s(j['mem'], 60), pids: _int(j['pids']),
      update: containerUpdates.contains(_s(j['update'], 20)) ? _s(j['update'], 20) : '',
      vpn: j['vpn'] is List ? [for (final v in (j['vpn'] as List).take(20)) if (v is String && _vpnRe.hasMatch(v)) v] : const [],
      open: OpenLink.parse(j['open']),
      schedule: ContainerSchedule.tryParse(j['schedule']),
    );
  }

  /// A newer image is waiting: in the registry (update) or here already (downloaded).
  bool get hasUpdate => update == 'update' || update == 'downloaded';
  String get updateWord => update == 'downloaded' ? 'Newer image here' : 'Update available';

  bool get running => state == 'running';
  String get shortId => id.substring(0, 12);

  /// A job on a schedule that is between runs: shown as waiting, not as stopped.
  bool get waiting => schedule != null && !running && !schedule!.running;

  /// The words on the pill.
  String get word => waiting ? 'Waiting' : schedule?.running == true ? 'Running its job' : switch (state) {
        'running' => health == 'unhealthy' ? 'Unhealthy' : health == 'starting' ? 'Starting' : 'Running',
        'restarting' => 'Restarting',
        'paused' => 'Paused',
        'created' => 'Created',
        'dead' => 'Dead',
        '' => 'Unknown',
        _ => 'Stopped',
      };

  /// ok | warn | bad | muted
  String get tone => waiting ? (schedule!.lastOk == false ? 'warn' : 'muted') : switch (state) {
        'running' => health == 'unhealthy' ? 'warn' : health == 'starting' ? 'muted' : 'ok',
        'restarting' => 'warn',
        'exited' || 'dead' => 'bad',
        _ => 'muted',
      };

  /// "8096 → 8096/tcp, 7359 → 7359/udp": Docker's ports without the addresses, each once.
  String get portWords {
    final out = <String>[];
    for (final p in ports.split(', ')) {
      final m = RegExp(r'(\d+)->(\d+/\w+)').firstMatch(p);
      if (m == null) continue;
      final w = '${m.group(1)} → ${m.group(2)}';
      if (!out.contains(w)) out.add(w);
    }
    return out.join(', ');
  }

  /// "12.5% CPU · 640MiB" when the list carried stats and it runs.
  String? get useWords {
    if (!running || (cpu == null && mem.isEmpty)) return null;
    final m = mem.split(' / ').first.trim();
    return [if (cpu != null) '${cpu!.toStringAsFixed(1)}% CPU', if (m.isNotEmpty) m].join(' · ');
  }
}

class ContainerList {
  final bool installed, running;
  final String error, version;
  final List<ContainerRow> containers;
  final int countRunning, countStopped, countUnhealthy;
  const ContainerList({this.installed = false, this.running = false, this.error = '', this.version = '', this.containers = const [],
      this.countRunning = 0, this.countStopped = 0, this.countUnhealthy = 0});

  /// How many have a newer image (panel 6.80.0).
  int get countUpdates => containers.where((r) => r.hasUpdate).length;

  static ContainerList? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['installed'] is! bool || d['containers'] is! List) return null;
    final rows = <ContainerRow>[for (final x in d['containers'] as List) if (ContainerRow.tryParse(x) case final r?) r];
    final c = d['counts'] is Map ? d['counts'] as Map : const {};
    return ContainerList(
      installed: d['installed'] as bool, running: d['running'] == true, error: _s(d['error'], 300), version: _s(d['version'], 40), containers: rows,
      countRunning: _int(c['running']) ?? rows.where((r) => r.running).length,
      countStopped: _int(c['stopped']) ?? rows.where((r) => !r.running).length,
      countUnhealthy: _int(c['unhealthy']) ?? rows.where((r) => r.health == 'unhealthy').length,
    );
  }

  /// The line under the title.
  String get headline {
    if (!installed) return 'Docker is not installed on this server';
    if (!running) return 'Docker is installed but not running${error.isEmpty ? '' : ' ($error)'}';
    if (containers.isEmpty) return 'No containers yet';
    return '$countRunning running, $countStopped stopped${countUnhealthy > 0 ? ', $countUnhealthy unhealthy' : ''}'
        '${countUpdates > 0 ? ', $countUpdates with an update' : ''}';
  }

  /// Search by name, image or Compose project.
  List<ContainerRow> filter(String q, {bool stoppedOnly = false, bool updatesOnly = false}) {
    final t = q.trim().toLowerCase();
    return containers.where((r) {
      if (stoppedOnly && r.running) return false;
      if (updatesOnly && !r.hasUpdate) return false;
      return t.isEmpty || r.name.toLowerCase().contains(t) || r.image.toLowerCase().contains(t) || r.project.toLowerCase().contains(t);
    }).toList();
  }
}

class ContainerPort {
  final String container, hostIp, hostPort;
  final String? vpn; // panel 6.82.0: its Quick VPN address, when it is published on 127.0.0.1 and passed on
  const ContainerPort(this.container, this.hostIp, this.hostPort, [this.vpn]);
  String get words => hostPort.isEmpty ? '$container (not published)'
      : vpn != null ? '$vpn (VPN only) → $container'
      : '${hostIp.isEmpty || hostIp == '0.0.0.0' || hostIp == '::' ? '' : hostIp == '127.0.0.1' ? 'this server only, ' : '$hostIp:'}$hostPort → $container';
}

/// What the daily image check found (panel 6.80.0, in the details since 6.82.0).
class ContainerUpdate {
  final String status, ref, error;
  const ContainerUpdate(this.status, this.ref, this.error);
  bool get waiting => status == 'update' || status == 'downloaded';
}

class ContainerNet {
  final String name, ip, gateway, mac;
  const ContainerNet(this.name, this.ip, this.gateway, this.mac);
}

class ContainerMount {
  final String type, name, source, destination;
  final bool rw;
  const ContainerMount(this.type, this.name, this.source, this.destination, this.rw);
  /// "volume jf_cache" or the folder on the server.
  String get from => type == 'volume' ? 'volume $name' : source;
}

/// One container's details. The panel sends only the names of its variables, never their values.
class ContainerDetail {
  final String id, name, image, created, user, networkMode, restartPolicy, composeProject;
  final String? icon;
  final List<String> command, envNames;
  final String status, started, finished, error, health;
  final int? exitCode, restarts, memoryLimit, sizeRw;
  final bool oomKilled, privileged;
  final double cpus;
  final List<ContainerPort> ports;
  final List<ContainerNet> networks;
  final List<ContainerMount> mounts;
  final int labels;
  final ContainerUpdate? update;
  final List<OpenLink> open; // panel 7.9.25
  final ContainerSchedule? schedule; // panel 7.9.27
  final List<String> recreateBlocked; // panel 7.9.38: what Recreate would refuse ("devices"...), said before it is pressed
  const ContainerDetail({required this.id, this.name = '', this.image = '', this.created = '', this.user = '', this.networkMode = '',
      this.restartPolicy = '', this.composeProject = '', this.icon, this.command = const [], this.envNames = const [], this.status = '',
      this.started = '', this.finished = '', this.error = '', this.health = '', this.exitCode, this.restarts, this.memoryLimit, this.sizeRw,
      this.oomKilled = false, this.privileged = false, this.cpus = 0, this.ports = const [], this.networks = const [], this.mounts = const [],
      this.labels = 0, this.update, this.open = const [], this.schedule, this.recreateBlocked = const []});

  static ContainerDetail? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null) return null;
    final id = _s(d['id'], 64);
    if (!_idRe.hasMatch(id)) return null;
    final st = d['state'] is Map ? d['state'] as Map : const {};
    List<String> strings(Object? v, int n, int max) => v is List ? [for (final x in v.take(max)) if (x is String) _s(x, n)] : const [];
    List<Map> maps(Object? v) => v is List ? [for (final x in v.take(100)) if (x is Map) x] : const [];
    final ic = _s(d['icon'], 80), status = _s(st['status'], 20), h = _s(st['health'], 20);
    return ContainerDetail(
      id: id, name: _s(d['name'], 200), image: _s(d['image'], 300), created: _s(d['created'], 40), user: _s(d['user'], 100),
      networkMode: _s(d['network_mode'], 100), restartPolicy: _s(d['restart_policy'], 30), composeProject: _s(d['compose_project'], 100),
      icon: _iconRe.hasMatch(ic) ? ic : null,
      command: strings(d['command'], 300, 40), envNames: strings(d['env_names'], 128, 200),
      status: containerStates.contains(status) ? status : '', started: _s(st['started'], 40), finished: _s(st['finished'], 40),
      error: _s(st['error'], 300), health: containerHealth.contains(h) ? h : '', exitCode: _int(st['exit_code']), oomKilled: st['oom_killed'] == true,
      restarts: _int(d['restarts']), memoryLimit: _int(d['memory_limit']), sizeRw: _int(d['size_rw']), privileged: d['privileged'] == true,
      cpus: _num(d['cpus']) ?? 0, labels: _int(d['labels']) ?? 0,
      ports: [for (final p in maps(d['ports'])) ContainerPort(_s(p['container'], 30), _s(p['host_ip'], 60), _s(p['host_port'], 10),
          p['vpn'] is String && _vpnRe.hasMatch(p['vpn'] as String) ? p['vpn'] as String : null)],
      update: d['update'] is Map && containerUpdates.contains((d['update'] as Map)['status'])
          ? ContainerUpdate(_s((d['update'] as Map)['status'], 20), _s((d['update'] as Map)['ref'], 300), _s((d['update'] as Map)['error'], 300)) : null,
      networks: [for (final n in maps(d['networks'])) ContainerNet(_s(n['name'], 100), _s(n['ip'], 60), _s(n['gateway'], 60), _s(n['mac'], 30))],
      open: OpenLink.parse(d['open']),
      schedule: ContainerSchedule.tryParse(d['schedule']),
      recreateBlocked: [for (final x in strings(d['recreate_blocked'], 120, 10)) if (x.trim().isNotEmpty) x.trim()],
      mounts: [for (final m in maps(d['mounts'])) ContainerMount(_s(m['type'], 20), _s(m['name'], 100), _s(m['source'], 300), _s(m['destination'], 300), m['rw'] == true)],
    );
  }

  bool get running => status == 'running';

  /// Why Recreate cannot be used from the panel (panel 7.9.38), or '' when it can.
  String get recreateBlockedWords => recreateBlocked.isEmpty
      ? ''
      : 'It cannot be recreated from the panel, because it has ${recreateBlocked.join('; ')}. Recreate it on the command line (or with Compose) instead.';

  /// The ports that are published, each once (Docker lists IPv4 and IPv6 separately).
  List<String> get portWords {
    final out = <String>[];
    for (final p in ports) {
      if (p.hostPort.isEmpty) continue;
      final w = p.words;
      if (!out.contains(w)) out.add(w);
    }
    return out;
  }

  /// "0 (ended normally)", "137 (killed: out of memory)"; null while it runs.
  String? get exitWords {
    final e = exitCode;
    if (running || e == null || status.isEmpty || status == 'created') return null;
    return '$e (${e == 0 ? 'ended normally' : oomKilled ? 'killed: out of memory' : e == 137 ? 'killed' : e == 143 ? 'stopped' : 'an error'})';
  }

  /// "1.5 CPUs, 2.0 GB memory" or "none".
  String get limitWords {
    final parts = [if (cpus > 0) '${cpus % 1 == 0 ? cpus.toInt() : cpus} CPUs', if ((memoryLimit ?? 0) > 0) '${bytesWords(memoryLimit!)} memory'];
    return parts.isEmpty ? 'none' : parts.join(', ');
  }
}

/// "2.0 GB"
String bytesWords(int n) {
  const u = ['B', 'KB', 'MB', 'GB', 'TB'];
  var v = n.toDouble();
  var i = 0;
  while (v >= 1024 && i < u.length - 1) { v /= 1024; i++; }
  return '${v >= 10 || i == 0 ? v.toStringAsFixed(0) : v.toStringAsFixed(1)} ${u[i]}';
}

/// One line of a container's log: Docker's time, then the text.
class LogLine {
  final String time; // "2026-12-02T10:00:00.100000000Z", or empty
  final String text;
  const LogLine(this.time, this.text);
  static final _ts = RegExp(r'^(\d{4}-\d\d-\d\dT[\d:.]+Z) ?');
  factory LogLine.parse(String l) {
    final m = _ts.firstMatch(l);
    return m == null ? LogLine('', l) : LogLine(m.group(1)!, l.substring(m.end));
  }
  DateTime? get at => time.isEmpty ? null : DateTime.tryParse(time);
}

class ContainerLog {
  final List<LogLine> lines;
  final bool truncated;
  final int now;
  const ContainerLog(this.lines, this.truncated, this.now);

  static ContainerLog? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['lines'] is! List) return null;
    return ContainerLog([for (final l in (d['lines'] as List).take(2000)) if (l is String) LogLine.parse(_s(l, 4000))], d['truncated'] == true, _int(d['now']) ?? 0);
  }
}

/// Following a log: the lines of a later answer that are newer than the last one already shown. Docker's `since` is in
/// whole seconds, so the same lines can come again; they are recognised by their time.
List<LogLine> newerLines(List<LogLine> have, List<LogLine> got) {
  final last = have.lastWhere((l) => l.time.isNotEmpty, orElse: () => const LogLine('', '')).time;
  if (last.isEmpty) return got;
  return got.where((l) => l.time.isEmpty || l.time.compareTo(last) > 0).toList();
}

/// The `since` to ask with next: the answer's time minus a second, so nothing in that second is missed.
int nextSince(int now) => now > 1 ? now - 1 : 0;

class ContainerActed {
  final String action;
  final ContainerRow? container;
  const ContainerActed(this.action, this.container);

  static ContainerActed? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null) return null;
    final a = _s(d['action'], 10);
    if (!containerActions.contains(a)) return null;
    return ContainerActed(a, ContainerRow.tryParse(d['container']));
  }
}

/// An app logo: a small PNG the panel sent over the pinned connection, or null for anything odd.
Uint8List? logoPng(Object? json) {
  final d = envelopeData(json);
  final logo = d?['logo'];
  if (logo is! Map || logo['type'] != 'image/png' || logo['data'] is! String) return null;
  final data = logo['data'] as String;
  if (data.length > 200 * 1024 * 4 ~/ 3 + 8) return null;
  try {
    final b = base64Decode(data);
    return b.length > 8 && b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47 ? b : null;
  } on FormatException {
    return null;
  }
}

/// A container's resource history (panel 7.9.27; the web's History tab). Values are null where nothing was recorded.
class HistoryPoint {
  final int t;
  final double? cpu, mem, rx, tx; // cpu: % of the whole machine; mem: bytes; rx, tx: bytes a second
  const HistoryPoint(this.t, {this.cpu, this.mem, this.rx, this.tx});
  double? operator [](String k) => switch (k) { 'cpu' => cpu, 'mem' => mem, 'rx' => rx, 'tx' => tx, _ => null };
}

const containerHistoryRanges = ['1h', '6h', '24h', '7d'];

class ContainerHistory {
  final String name, range;
  final int step;
  final List<HistoryPoint> points;
  final double? memLimit, peakCpu, peakMem;
  const ContainerHistory(this.name, this.range, this.step, this.points, {this.memLimit, this.peakCpu, this.peakMem});

  static ContainerHistory? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['points'] is! List) return null;
    final range = _s(d['range'], 4);
    final step = _int(d['step']) ?? 0;
    if (!containerHistoryRanges.contains(range) || step < 1) return null;
    double? v(Object? x) => x is num && x.isFinite && x >= 0 ? x.toDouble() : null;
    final pts = <HistoryPoint>[];
    for (final p in (d['points'] as List).take(2000)) {
      if (p is! Map || p['t'] is! int) continue;
      final t = p['t'] as int;
      if (pts.isNotEmpty && t <= pts.last.t) continue; // oldest first, each time once
      pts.add(HistoryPoint(t, cpu: v(p['cpu']), mem: v(p['mem']), rx: v(p['rx']), tx: v(p['tx'])));
    }
    final peak = d['peak'] is Map ? d['peak'] as Map : const {};
    final lim = v(d['mem_limit']);
    return ContainerHistory(_s(d['name'], 200), range, step, pts, memLimit: lim != null && lim > 0 ? lim : null, peakCpu: v(peak['cpu']), peakMem: v(peak['mem']));
  }

  bool get isEmpty => points.every((p) => p.cpu == null && p.mem == null && p.rx == null && p.tx == null);

  /// The runs of points with a value for [k] that follow each other (no more than 3 steps apart): a gap is a break.
  List<List<HistoryPoint>> segments(String k) {
    final out = <List<HistoryPoint>>[];
    List<HistoryPoint>? cur;
    for (final p in points) {
      if (p[k] == null) { cur = null; continue; }
      if (cur == null || p.t - cur.last.t > 3 * step) { cur = [p]; out.add(cur); } else { cur.add(p); }
    }
    return out;
  }

  double? maxOf(String k) {
    double? m;
    for (final p in points) { final x = p[k]; if (x != null && (m == null || x > m)) m = x; }
    return m;
  }
}

/// Bytes a second in words: "1.2 MB/s".
String rateWords(double v) {
  if (v < 1000) return '${v.round()} B/s';
  if (v < 1e6) return '${(v / 1e3).toStringAsFixed(v < 1e4 ? 1 : 0)} kB/s';
  if (v < 1e9) return '${(v / 1e6).toStringAsFixed(v < 1e7 ? 1 : 0)} MB/s';
  return '${(v / 1e9).toStringAsFixed(1)} GB/s';
}

class ContainerScheduled {
  final ContainerSchedule? schedule; // null: the schedule was ended
  final ContainerRow? container;
  const ContainerScheduled(this.schedule, this.container);

  static ContainerScheduled? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || !d.containsKey('schedule')) return null;
    return ContainerScheduled(ContainerSchedule.tryParse(d['schedule']), ContainerRow.tryParse(d['container']));
  }
}

final _recreateJobRe = RegExp(r'^[0-9a-f]{8,32}$');
final _containerIdRe = RegExp(r'^[0-9a-f]{64}$');

/// A Recreate on the server (panel 7.9.28), followed every 2 seconds until it ends.
class RecreateJob {
  final String id, title, status, error;
  final List<String> lines;
  final String newId; // when done: the container's id now (a new one after a recreate)
  final bool unchanged; // when done: there was no newer image, nothing changed
  const RecreateJob({required this.id, this.title = '', this.status = '', this.error = '', this.lines = const [], this.newId = '', this.unchanged = false});

  static RecreateJob? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null) return null;
    final id = _s(d['id'], 32), st = _s(d['status'], 10);
    if (!_recreateJobRe.hasMatch(id) || !const ['running', 'done', 'failed'].contains(st)) return null;
    final res = d['result'] is Map ? d['result'] as Map : const {};
    final nid = _s(res['id'], 64);
    return RecreateJob(id: id, title: _s(d['title'], 200), status: st, error: _s(d['error'], 300),
        lines: [for (final l in (d['lines'] is List ? d['lines'] as List : const []).take(60)) if (l is String) _s(l, 400)],
        newId: _containerIdRe.hasMatch(nid) ? nid : '', unchanged: res['unchanged'] == true);
  }

  bool get running => status == 'running';
  bool get ok => status == 'done';

  /// Its log without a line that only repeats [error], which is shown above it (app 0.63.0: a refusal was shown twice).
  List<String> get logLines {
    final e = error.trim();
    return ok || running || e.isEmpty ? lines : [for (final l in lines) if (l.trim() != e) l];
  }
}

/// The job a Recreate started, or null.
String? recreateStarted(Object? json) {
  final d = envelopeData(json);
  final j = d == null ? '' : _s(d['job'], 32);
  return _recreateJobRe.hasMatch(j) ? j : null;
}

final _runRe = RegExp(r'^[0-9a-f]{32}$');

/// One run of a container on a schedule (panel 7.9.30; the web's Runs tab): one start of its service, from its journal.
class JobRun {
  final String run, status, signal, reason; // status: running, ok, failed or unknown
  final int start, end, seconds, lines;
  final int? exitCode;
  const JobRun(this.run, this.status, {this.start = 0, this.end = 0, this.seconds = 0, this.lines = 0, this.exitCode, this.signal = '', this.reason = ''});

  static JobRun? tryParse(Object? j) {
    if (j is! Map) return null;
    final run = _s(j['run'], 32), st = _s(j['status'], 10);
    if (!_runRe.hasMatch(run) || !const ['running', 'ok', 'failed', 'unknown'].contains(st)) return null;
    int n(Object? x) => x is int && x >= 0 ? x : 0;
    return JobRun(run, st, start: n(j['start']), end: n(j['end']), seconds: n(j['seconds']), lines: n(j['lines']),
        exitCode: _int(j['exit_code']), signal: _s(j['signal'], 20), reason: _s(j['reason'], 40));
  }

  bool get failed => status == 'failed';

  /// Stopped by the job's time limit (panel 7.9.34).
  bool get timedOut => status == 'failed' && reason == 'timeout';

  /// "Failed (code 2)", "Ended well", "Running now", "Not known".
  String get resultWords => switch (status) {
        'running' => 'Running now',
        'ok' => 'Ended well',
        'failed' => timedOut ? 'Timed out (stopped: it took too long)' : 'Failed${exitCode != null && exitCode != 0 ? ' (code $exitCode)' : signal.isNotEmpty ? ' (stopped by $signal)' : reason.isNotEmpty ? ' ($reason)' : ''}',
        _ => 'Not known',
      };

  /// ok | warn | bad | muted, for the pill.
  String get tone => switch (status) { 'ok' => 'ok', 'failed' => 'bad', 'running' => 'warn', _ => 'muted' };
}

/// How long, in words: "40 s", "3 min 5 s", "2 h 10 min".
String durationWords(int s) {
  if (s < 60) return '$s s';
  if (s < 3600) return '${s ~/ 60} min${s % 60 == 0 ? '' : ' ${s % 60} s'}';
  return '${s ~/ 3600} h${(s % 3600) ~/ 60 == 0 ? '' : ' ${(s % 3600) ~/ 60} min'}';
}

class JobRuns {
  final String name;
  final List<JobRun> runs; // newest first
  const JobRuns(this.name, this.runs);

  static JobRuns? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['runs'] is! List) return null;
    return JobRuns(_s(d['name'], 200), (d['runs'] as List).take(50).map(JobRun.tryParse).whereType<JobRun>().toList());
  }

  int get failedCount => runs.where((r) => r.failed).length;
}

class RunLine {
  final double t; // Unix seconds
  final String text;
  final bool systemd; // systemd's own line about starting or ending the run
  const RunLine(this.t, this.text, this.systemd);
}

/// What one run wrote (panel 7.9.30): its last 500 lines; [cut] lines before them are left out.
class RunLog {
  final String name;
  final JobRun? run;
  final List<RunLine> lines;
  final int cut;
  const RunLog(this.name, this.run, this.lines, this.cut);

  static RunLog? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['lines'] is! List) return null;
    final lines = <RunLine>[];
    for (final l in (d['lines'] as List).take(600)) {
      if (l is! Map || l['text'] is! String) continue;
      final t = l['t'];
      lines.add(RunLine(t is num && t.isFinite && t >= 0 ? t.toDouble() : 0, _s(l['text'], 500), l['systemd'] == true));
    }
    final cut = _int(d['cut']);
    return RunLog(_s(d['name'], 200), JobRun.tryParse(d['run']), lines, cut != null && cut > 0 ? cut : 0);
  }
}

/// One finished update of an update run (panel 7.9.33).
class UpdateResult {
  final String kind, name, why; // kind: container or stack
  final bool ok, rolledBack;
  const UpdateResult(this.kind, this.name, {this.ok = false, this.rolledBack = false, this.why = ''});

  String get words => ok ? 'Updated' : rolledBack ? 'Rolled back' : 'Failed';
  String get tone => ok ? 'ok' : rolledBack ? 'warn' : 'bad';
}

/// The progress of Update all, or of the daily automatic update (panel 7.9.33).
class UpdateAllProgress {
  final bool on, all;
  final String by, current;
  final int started, ended, total;
  final List<UpdateResult> done;
  final List<(String, String)> skipped; // (name, why)
  final List<String> containers, stacks; // what it will update (only in the answer that starts it)
  const UpdateAllProgress({this.on = false, this.all = false, this.by = '', this.current = '', this.started = 0, this.ended = 0, this.total = 0,
      this.done = const [], this.skipped = const [], this.containers = const [], this.stacks = const []});

  static UpdateAllProgress? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['on'] is! bool) return null;
    int n(Object? x) => x is int && x >= 0 ? x : 0;
    List<String> names(Object? x) => [for (final v in (x is List ? x : const []).take(500)) if (v is String && v.isNotEmpty) _s(v, 100)];
    return UpdateAllProgress(
      on: d['on'] == true, all: d['all'] == true, by: _s(d['by'], 64), current: _s(d['current'], 120),
      started: n(d['started']), ended: n(d['ended']), total: n(d['total']),
      done: [
        for (final r in (d['done'] is List ? d['done'] as List : const []).take(500))
          if (r is Map && r['name'] is String)
            UpdateResult(r['kind'] == 'stack' ? 'stack' : 'container', _s(r['name'], 100), ok: r['ok'] == true, rolledBack: r['rolled_back'] == true, why: _s(r['why'], 300)),
      ],
      skipped: [
        for (final r in (d['skipped'] is List ? d['skipped'] as List : const []).take(500))
          if (r is Map && r['name'] is String) (_s(r['name'], 100), _s(r['why'], 200)),
      ],
      containers: names(d['containers']), stacks: names(d['stacks']),
    );
  }

  bool get ran => started > 0;
  int get updated => done.where((r) => r.ok).length;
  int get rolledBack => done.where((r) => r.rolledBack).length;

  /// "Updating 2 of 3: web", "Checking the registries", or how it ended.
  String get headline {
    if (on) {
      if (current == 'checking the registries') return 'Checking the registries for newer images…';
      final what = current.replaceFirst(RegExp(r'^(container|stack) '), '');
      return total == 0 ? 'Starting…' : 'Updating ${done.length + 1} of $total${what.isEmpty ? '' : ': $what'}';
    }
    if (!ran) return '';
    final parts = ['$updated updated', if (rolledBack > 0) '$rolledBack rolled back', if (done.length - updated - rolledBack > 0) '${done.length - updated - rolledBack} failed',
      if (skipped.isNotEmpty) '${skipped.length} skipped'];
    return '${all ? 'Update all' : 'The automatic update'} ended: ${parts.join(', ')}.';
  }
}
