import 'dart:convert';
/// What the QR square (or a hand-typed address and code) tells the app.
class PairPayload {
  final String host; // "192.168.1.5:8443" or "panel.example.com"
  final String fingerprint; // SHA-256 of the panel certificate, upper-case hex, no colons
  final String code; // one-time pairing code

  const PairPayload(this.host, this.fingerprint, this.code);

  static final _host = RegExp(r'^[A-Za-z0-9.\-\[\]:]{1,100}$');
  static final _fp = RegExp(r'^[0-9A-F]{64}$');

  /// 0.75.3: a typed panel address, as the QR code carries it: "192.168.1.5:9443" or "panel.example.com". A pasted
  /// https:// in front or / behind is taken off; anything else odd gives null.
  static String? cleanHost(String typed) {
    var h = typed.trim();
    if (h.toLowerCase().startsWith('https://')) h = h.substring(8);
    while (h.endsWith('/')) {
      h = h.substring(0, h.length - 1);
    }
    if (h.isEmpty || h.contains('/') || !_host.hasMatch(h)) return null;
    final port = RegExp(r':(\d+)$').firstMatch(h);
    if (port != null && !h.startsWith('[')) {
      final n = int.parse(port.group(1)!);
      if (n < 1 || n > 65535) return null;
    }
    return h;
  }

  /// 0.75.4: [host] with its port replaced by [port] ("10.0.0.5:8443" and 9443 give "10.0.0.5:9443"; 443 is left
  /// out, as browsers do). An IPv6 address keeps its brackets.
  static String withPort(String host, int port) {
    final h = host.trim();
    String base;
    if (h.startsWith('[')) {
      final end = h.indexOf(']');
      base = end < 0 ? h : h.substring(0, end + 1);
    } else {
      final i = h.lastIndexOf(':');
      base = i < 0 ? h : h.substring(0, i);
    }
    return port == 443 ? base : '$base:$port';
  }

  /// Strips colons and spaces and upper-cases, so "46:2a:..." and "462A..." are the same.
  static String normaliseFingerprint(String s) =>
      s.replaceAll(RegExp(r'[^0-9A-Fa-f]'), '').toUpperCase();

  /// Returns null when the text is not one of our QR codes.
  static PairPayload? parse(Object? json) {
    if (json is! Map) return null;
    if (json['v'] != 1) return null;
    final host = json['host'], fp = json['fp'], code = json['code'];
    if (host is! String || fp is! String || code is! String) return null;
    final f = normaliseFingerprint(fp);
    if (!_host.hasMatch(host) || !_fp.hasMatch(f) || code.trim().isEmpty) return null;
    return PairPayload(host, f, code.trim());
  }
}

class Pairing {
  final String host, fingerprint, token, user, role, phoneId;
  final bool readOnly;
  const Pairing(this.host, this.fingerprint, this.token, this.user, this.role, this.phoneId, this.readOnly);
}

double? _d(Object? v) => v is num ? v.toDouble() : null;

class Usage {
  final double percent;
  final int used, total;
  const Usage(this.percent, this.used, this.total);
  static Usage? from(Object? j) {
    if (j is! Map || j['percent'] is! num) return null;
    return Usage(_d(j['percent'])!, (j['used'] as num?)?.toInt() ?? 0, (j['total'] as num?)?.toInt() ?? 0);
  }
}

class AlertItem {
  final String severity, title, detail;
  final String link; // the web panel page that deals with it, such as "/updates.html" (panel 7.9.70); '' before that
  const AlertItem(this.severity, this.title, this.detail, {this.link = ''});
}

/// The app's screen for the web panel page an alert names (0.74.3; panel 7.9.70 sends it with "Needs attention"), or ''
/// when the app has no screen for it (the Alerts tab is used then). "/storage.html#health" is the disks' SMART health.
String alertScreen(String link) {
  final path = link.split(RegExp(r'[?#]')).first;
  if (path == '/storage.html' && link.contains('#health')) return 'disks';
  return switch (path) {
    '/storage.html' || '/usage.html' => 'freespace',
    '/units.html' => 'services',
    '/updates.html' => 'updates',
    '/clock.html' => 'clock',
    '/backups.html' => 'backups',
    '/containers.html' || '/container.html' => 'containers',
    '/approvals.html' => 'approvals',
    '/hangguard.html' => 'hangguard',
    '/uptime.html' => 'uptime',
    '/dashboard.html' => 'performance',
    _ => '',
  };
}

class Summary {
  final String hostname, os, role;
  final int uptime;
  final double? cpu;
  final Usage? mem, disk;
  final int critical, warning;
  final List<AlertItem> alerts;
  final bool alertsKnown, rebootRequired, readOnly;
  final String? backupLine;
  final double? serverTime; // the server's clock, seconds since 1970 (0.75.2: Home compares it with the phone's)
  final int? movedPort, movedUntil; // 0.75.4 (panel 7.9.76): this phone reached the panel on its old port; the new one, and until when the old works
  final double? diskFullDays; // 0.76.12 (panel 7.9.91): the main disk would be full in this many days at last week's rate

  const Summary({
    required this.hostname, required this.os, required this.role, required this.uptime, this.cpu,
    this.mem, this.disk, required this.critical, required this.warning, required this.alerts,
    required this.alertsKnown, required this.rebootRequired, required this.readOnly, this.backupLine, this.serverTime, this.movedPort, this.movedUntil,
    this.diskFullDays,
  });

  /// "full in ~12 days" for Home and the home-screen widget, when within [diskSoonDays]; null otherwise.
  String? get diskFullWords => diskFullDays == null || diskFullDays! > diskSoonDays ? null : 'full in ~${fullInWords(diskFullDays!)}';

  /// Tolerant of missing parts: the server sends null for a source that failed.
  factory Summary.fromJson(Map<String, dynamic> j) {
    final al = j['alerts'];
    final top = <AlertItem>[];
    int crit = 0, warn = 0;
    if (al is Map) {
      crit = (al['critical'] as num?)?.toInt() ?? 0;
      warn = (al['warning'] as num?)?.toInt() ?? 0;
      for (final a in (al['top'] as List? ?? const [])) {
        if (a is Map) top.add(AlertItem('${a['severity']}', '${a['title']}', '${a['detail'] ?? ''}', link: a['link'] is String ? a['link'] as String : ''));
      }
    }
    String? backup;
    final b = j['backup'];
    if (b is Map) {
      final last = b['last'];
      if (b['running'] == true) {
        backup = 'Running now';
      } else if (last is Map) {
        backup = last['ok'] == true ? 'Last backup succeeded' : 'Last backup FAILED';
      } else {
        backup = 'No backup yet';
      }
    }
    final r = j['reboot'];
    final ph = j['phone'];
    final mv = j['moved'];
    final mp = mv is Map && mv['port'] is int && (mv['port'] as int) >= 1 && (mv['port'] as int) <= 65535 ? mv['port'] as int : null;
    return Summary(
      hostname: '${j['hostname'] ?? 'server'}', os: '${j['os'] ?? ''}', role: '${j['role'] ?? ''}',
      uptime: (j['uptime'] as num?)?.toInt() ?? 0, cpu: _d(j['cpu_percent']),
      mem: Usage.from(j['mem']), disk: Usage.from(j['disk']), critical: crit, warning: warn, alerts: top,
      alertsKnown: al is Map, rebootRequired: r is Map && r['required'] == true,
      readOnly: ph is Map && ph['read_only'] == true, backupLine: backup, serverTime: _d(j['time']),
      movedPort: mp, movedUntil: mp != null && mv is Map && mv['until'] is int ? mv['until'] as int : null,
      diskFullDays: _fullDays(j['disk_forecast']),
    );
  }
}

/// Within this many days, Home and the widget say when the disk would be full (0.76.12).
const diskSoonDays = 30;

double? _fullDays(Object? f) {
  if (f is! Map || f['state'] != 'filling') return null;
  final d = f['days_left'];
  return d is num && d >= 0 ? d.toDouble() : null;
}

/// "9 hours", "12 days", "3 months"
String fullInWords(double days) {
  if (days < 1.5) {
    final h = (days * 24).round().clamp(1, 36);
    return '$h hour${h == 1 ? '' : 's'}';
  }
  if (days < 60) return '${days.round()} days';
  return '${(days / 30.4).round()} months';
}

String formatUptime(int s) {
  final d = s ~/ 86400, h = (s % 86400) ~/ 3600, m = (s % 3600) ~/ 60;
  if (d > 0) return '${d}d ${h}h';
  if (h > 0) return '${h}h ${m}m';
  return '${m}m';
}


/// One systemd unit from GET /api/units.
class UnitInfo {
  final String name, description, active, sub, fileState, type;
  const UnitInfo(this.name, this.description, this.active, this.sub, this.fileState, this.type);

  factory UnitInfo.fromJson(Map<String, dynamic> j) {
    final n = '${j['name'] ?? ''}';
    return UnitInfo(n, '${j['description'] ?? ''}', '${j['active'] ?? ''}', '${j['sub'] ?? ''}',
        '${j['file_state'] ?? ''}', '${j['type'] ?? (n.contains('.') ? n.split('.').last : '')}');
  }

  bool get running => active == 'active';
  bool get failed => active == 'failed';
}

enum UnitFilter { services, failed, all }

/// Case-insensitive search on name and description, then the chosen filter. Failed units come first.
List<UnitInfo> filterUnits(List<UnitInfo> all, String query, UnitFilter f) {
  final q = query.trim().toLowerCase();
  final out = all.where((u) {
    if (q.isNotEmpty && !u.name.toLowerCase().contains(q) && !u.description.toLowerCase().contains(q)) return false;
    switch (f) {
      case UnitFilter.services: return u.type == 'service' || q.isNotEmpty;
      case UnitFilter.failed: return u.failed;
      case UnitFilter.all: return true;
    }
  }).toList();
  out.sort((a, b) {
    if (a.failed != b.failed) return a.failed ? -1 : 1;
    return a.name.compareTo(b.name);
  });
  return out;
}

/// Stopping or restarting these can cut the phone off from the panel itself.
bool isRiskyUnit(String name) =>
    const ['adminpanel.service', 'nginx.service', 'ssh.service', 'sshd.service', 'systemd-networkd.service', 'NetworkManager.service']
        .contains(name);


/// One pending package update from GET /api/updates.
class PackageUpdate {
  final String name, suite, newVersion, oldVersion;
  final bool security;
  const PackageUpdate(this.name, this.suite, this.newVersion, this.oldVersion, this.security);
  factory PackageUpdate.fromJson(Map<String, dynamic> j) => PackageUpdate('${j['name'] ?? ''}', '${j['suite'] ?? ''}',
      '${j['new'] ?? ''}', '${j['old'] ?? ''}', j['security'] == true);
}

class UpdatesOverview {
  final List<PackageUpdate> packages;
  final int? cacheAge; // seconds since the package lists were refreshed
  final bool rebootRequired;
  const UpdatesOverview(this.packages, this.cacheAge, this.rebootRequired);
  int get securityCount => packages.where((p) => p.security).length;

  factory UpdatesOverview.fromJson(Map<String, dynamic> j) => UpdatesOverview(
        [for (final p in (j['packages'] as List? ?? const [])) if (p is Map) PackageUpdate.fromJson(Map<String, dynamic>.from(p))],
        (j['cache_age'] as num?)?.toInt(), j['reboot_required'] == true);
}

/// The background apt job (GET /api/updates/job). [lines] holds only the lines after `since`.
class JobState {
  final String id, kind, status; // status: none, running, done, failed
  final int? returncode;
  final List<String> lines;
  final int next;
  const JobState(this.id, this.kind, this.status, this.returncode, this.lines, this.next);
  bool get running => status == 'running';
  bool get finished => status == 'done' || status == 'failed';
  factory JobState.fromJson(Map<String, dynamic> j) => JobState('${j['id'] ?? ''}', '${j['kind'] ?? ''}', '${j['status'] ?? 'none'}',
      (j['returncode'] as num?)?.toInt(), [for (final l in (j['lines'] as List? ?? const [])) '$l'], (j['next'] as num?)?.toInt() ?? 0);
}

/// GET /api/schedule: the booked restart, if any. [now] is the SERVER's clock, so phone clock errors do not matter.
class ScheduleInfo {
  final bool scheduled;
  final int? epoch;
  final String? mode;
  final int now;
  const ScheduleInfo(this.scheduled, this.epoch, this.mode, this.now);
  factory ScheduleInfo.fromJson(Map<String, dynamic> j) => ScheduleInfo(
        j['scheduled'] == true, (j['epoch'] as num?)?.toInt(), j['mode'] as String?, (j['now'] as num?)?.toInt() ?? 0);
}

class RebootInfo {
  final bool required, kernelBehind;
  final int? days;
  final List<String> packages;
  const RebootInfo(this.required, this.kernelBehind, this.days, this.packages);
  factory RebootInfo.fromJson(Map<String, dynamic> j) => RebootInfo(j['required'] == true, j['kernel_behind'] == true,
      (j['days'] as num?)?.toInt(), [for (final p in (j['packages'] as List? ?? const [])) '$p']);
}

/// Whole minutes from [now] to [target], rounded up, because the server counts whole minutes.
int minutesUntil(DateTime target, DateTime now) => (target.difference(now).inSeconds / 60).ceil();

/// The next time the clock shows [hour]:00: today if that is at least 5 minutes away, otherwise tomorrow.
DateTime nextAtHour(DateTime now, int hour) {
  final t = DateTime(now.year, now.month, now.day, hour);
  return t.difference(now).inMinutes < 5 ? DateTime(now.year, now.month, now.day + 1, hour) : t;
}

String formatAge(int? s) {
  if (s == null) return 'never';
  if (s < 90) return 'just now';
  if (s < 5400) return '${(s / 60).round()} min ago';
  if (s < 129600) return '${(s / 3600).round()} h ago';
  return '${(s / 86400).round()} days ago';
}

const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// "Wed 18 Nov, 03:00" in the phone's own time zone.
String formatWhen(DateTime t) =>
    '${_days[t.weekday - 1]} ${t.day} ${_months[t.month - 1]}, ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// 1536 -> "1.5 KB", 8 GiB -> "8.0 GB", 500 GiB -> "500 GB".
String formatBytes(num b) {
  const u = ['B', 'KB', 'MB', 'GB', 'TB', 'PB'];
  var v = b.toDouble();
  var i = 0;
  while (v >= 1024 && i < u.length - 1) { v /= 1024; i++; }
  return '${v >= 100 || i == 0 ? v.round() : v.toStringAsFixed(1)} ${u[i]}';
}

/// Reads the message out of an error answer. Version-1 answers use {"error": {"code", "message"}}; older and
/// routing-level answers use {"detail": "..."}.
String? errorMessage(Object? json) {
  if (json is! Map) return null;
  final e = json['error'];
  if (e is Map && e['message'] is String) return e['message'] as String;
  final d = json['detail'];
  return d is String ? d : null;
}

String? errorCode(Object? json) {
  if (json is! Map) return null;
  final e = json['error'];
  return e is Map && e['code'] is String ? e['code'] as String : null;
}

/// What the panel says this phone may do (GET /api/mobile/v1/capabilities). The panel decides; the app only shows
/// what is allowed, and the panel checks again on every request.
class Capabilities {
  final int apiVersion;
  final String serverVersion, minAppVersion, role, effectiveRole;
  final bool view, serviceActions, updatesRun, restartSchedule, backupRun, rebootNow, auditView, maintenance;
  final bool approvalRequest, approvalDecide, approvalNeededUpdates, approvalNeededBackup; // two-person approval (panel 6.10.0)
  final bool presetsRun, tempAccess; // command presets and temporary read-only access (panel 6.11.0)
  final bool packagesChange; // install and remove software (panel 6.47.0; admins on a full phone, when switched on in the web panel)
  final bool backupDelete; // delete a backup copy from the phone (panel 6.35.0; admins on a full phone, when switched on in the web panel)
  final bool restore; // browse and restore backups from the phone (panel 6.31.0; admins on a full phone, when switched on in the web panel)
  final bool presetsEdit; // add, change and delete presets from the phone (panel 6.24.0; admins on a full phone, when switched on in the web panel)
  final bool pushInfo; // how to subscribe to push alerts (panel 6.12.0, admins on a full phone)
  final bool snippets; // look at and copy your Terminal snippets (panel 6.54.0, admins on a full phone)
  final bool fleetSchedule; // change the scheduled updates of the servers (panel 6.64.0, admins on a full phone)
  final bool clockFix; // restart network time, set the clock from the hardware clock (panel 6.66.0, operators and admins on a full phone)
  final bool containerActions; // start, stop, restart a Docker container (panel 6.79.0, operators and admins on a full phone)
  final bool stacksView, stackActions; // see stacks; deploy, update, take down (panel 6.89.0, admins on a full phone)
  final bool templates; // start an app template, or make it a stack (panel 6.90.0, admins on a full phone)
  final bool powerNow; // restart or shut down at once (panel 6.93.0, admins on a full phone, when the web panel allows it)
  final bool containerBackups; // container and stack backups: list, back up now, put back (panel 6.95.0, admins on a full phone)
  final bool offsite; // the copy to another server: its state, the last copies, Copy now (panel 7.0.0, admins on a full phone)
  final bool containerSchedule; // change or end a container's schedule (panel 7.9.27, admins on a full phone)
  final bool containerRecreate; // Recreate a container with the newest image (panel 7.9.28, admins on a full phone)
  final bool clockServers; // time servers beside the system's own (panel 7.9.36, admins on a full phone)
  final bool clockSet; // set the server's clock from the phone's own clock (panel 7.9.74, admins on a full phone)
  final bool signinEndAny; // "Not me" for another account's new sign-in (panel 7.9.77, admins on a full phone)
  final bool freespaceClean; // the safe clean-ups on Free space (panel 7.9.81, admins on a full phone)
  final bool panelportClose; // close the panel's old port after a move (panel 7.9.83, admins on a full phone)
  final bool weeklyReportManage; // switch the weekly report on, its day and hour, send now (panel 7.9.94, admins on a full phone)
  final bool uptimeManage; // check now, pause and resume an uptime monitor (panel 7.9.42, admins on a full phone)
  final bool hangguardManage; // the Hang guard's switches (panel 7.9.57, admins on a full phone)
  final bool containerUpdateAll; // Update all: every container and stack with a newer image (panel 7.9.33, admins on a full phone)
  final bool files; // the File manager (panel 7.9.129, admins on a full phone, when switched on in the web panel)
  final String packageTool; // 'apt', or 'dnf' on Fedora and the RHEL family (panel 7.3.1); 'apt' from an older panel
  final Map<String, bool> features;
  final int? serverEpoch;
  final bool legacy; // true when the panel is older than 6.4.0 and the answer was guessed from the role

  const Capabilities({
    this.apiVersion = 0, this.serverVersion = '', this.minAppVersion = '', this.role = '', this.effectiveRole = '',
    this.view = true, this.serviceActions = false, this.updatesRun = false, this.restartSchedule = false,
    this.backupRun = false, this.rebootNow = false, this.auditView = false, this.maintenance = false, this.features = const {},
    this.approvalRequest = false, this.approvalDecide = false, this.approvalNeededUpdates = false, this.approvalNeededBackup = false,
    this.presetsRun = false, this.tempAccess = false, this.pushInfo = false, this.snippets = false, this.fleetSchedule = false, this.clockFix = false, this.containerActions = false, this.stacksView = false, this.stackActions = false, this.templates = false, this.powerNow = false, this.containerBackups = false, this.offsite = false, this.containerSchedule = false, this.containerRecreate = false, this.containerUpdateAll = false, this.clockServers = false, this.clockSet = false, this.signinEndAny = false, this.freespaceClean = false, this.panelportClose = false, this.weeklyReportManage = false, this.uptimeManage = false, this.hangguardManage = false, this.presetsEdit = false, this.restore = false, this.backupDelete = false, this.packagesChange = false, this.files = false,
    this.serverEpoch, this.legacy = false, this.packageTool = 'apt',
  });

  /// For a panel without the v1 contract: what the app did before 0.6.0.
  factory Capabilities.legacy({required String role, required bool readOnly}) {
    final ok = !readOnly && (role == 'admin' || role == 'operator');
    return Capabilities(role: role, effectiveRole: readOnly ? 'viewer' : role, serviceActions: ok, updatesRun: ok,
        restartSchedule: ok, backupRun: ok, legacy: true);
  }

  /// Returns null when [json] is not a successful version-1 capabilities answer.
  static Capabilities? tryParse(Object? json) {
    if (json is! Map || json['ok'] != true) return null;
    final d = json['data'];
    if (d is! Map) return null;
    final c = d['capabilities'] is Map ? d['capabilities'] as Map : const {};
    final id = d['identity'] is Map ? d['identity'] as Map : const {};
    final f = d['features'] is Map ? d['features'] as Map : const {};
    final t = json['server_time'];
    final sys = d['system'] is Map ? d['system'] as Map : const {};
    bool b(String k) => c[k] == true;
    return Capabilities(
      apiVersion: d['api_version'] is int ? d['api_version'] as int : 0,
      serverVersion: '${d['server_version'] ?? ''}', minAppVersion: '${d['min_app_version'] ?? ''}',
      role: '${id['role'] ?? ''}', effectiveRole: '${id['effective_role'] ?? id['role'] ?? ''}',
      view: c['view'] != false, serviceActions: b('service_actions'), updatesRun: b('updates_run'),
      restartSchedule: b('restart_schedule'), backupRun: b('backup_run'), rebootNow: b('reboot_now'), auditView: b('audit_view'), maintenance: b('maintenance'),
      approvalRequest: b('approval_request'), approvalDecide: b('approval_decide'), approvalNeededUpdates: b('approval_needed_updates'), approvalNeededBackup: b('approval_needed_backup'),
      presetsRun: b('presets_run'), tempAccess: b('temp_access'), pushInfo: b('push_info'), snippets: b('snippets'), fleetSchedule: b('fleet_schedule'), clockFix: b('clock_fix'), containerActions: b('container_actions'), stacksView: b('stacks_view'), stackActions: b('stack_actions'), templates: b('templates'), powerNow: b('power_now'), containerBackups: b('container_backups'), offsite: b('offsite'), containerSchedule: b('container_schedule'), containerRecreate: b('container_recreate'), containerUpdateAll: b('container_update_all'), clockServers: b('clock_servers'), clockSet: b('clock_set'), signinEndAny: b('signin_end_any'), freespaceClean: b('freespace_clean'), panelportClose: b('panelport_close'), weeklyReportManage: b('weekly_report_manage'), uptimeManage: b('uptime_manage'), hangguardManage: b('hangguard_manage'), presetsEdit: b('presets_edit'), restore: b('restore'), backupDelete: b('backup_delete'), packagesChange: b('packages_change'), files: b('files'),
      features: {for (final e in f.entries) '${e.key}': e.value == true},
      serverEpoch: t is Map && t['epoch'] is int ? t['epoch'] as int : null,
      packageTool: sys['package_tool'] == 'dnf' ? 'dnf' : 'apt',
    );
  }

  bool feature(String name) => features[name] == true;
  bool get canChangeAnything => serviceActions || updatesRun || restartSchedule || backupRun;
}

/// The data part of a successful version-1 answer, or null when [json] is not one.
Map<String, dynamic>? envelopeData(Object? json) {
  if (json is! Map || json['ok'] != true || json['data'] is! Map) return null;
  return Map<String, dynamic>.from(json['data'] as Map);
}

/// One event from the panel's alert center (shape: docs/server-contract-v1.md, section 7).
class AppEvent {
  final String id, type, severity, title, detail;
  final String? targetKind, targetName, screen;
  final Map<String, dynamic> params;
  final int created; // seconds since 1970, panel time
  final bool read;
  final bool muted; // held during a maintenance window: listed, but no badge and no notification
  const AppEvent({
    required this.id, required this.type, required this.severity, required this.title, this.detail = '',
    this.targetKind, this.targetName, this.screen, this.params = const {}, this.created = 0, this.read = false, this.muted = false,
  });

  /// The number at the end of the id; ids only ever grow.
  int get seq => int.tryParse(RegExp(r'(\d+)$').firstMatch(id)?.group(1) ?? '') ?? 0;
  bool get critical => severity == 'critical';
  AppEvent asRead() => AppEvent(id: id, type: type, severity: severity, title: title, detail: detail, targetKind: targetKind,
      targetName: targetName, screen: screen, params: params, created: created, read: true, muted: muted);

  static AppEvent? tryParse(Object? j) {
    if (j is! Map || j['id'] is! String || j['title'] is! String) return null;
    final t = j['target'], d = j['deep_link'];
    return AppEvent(
      id: j['id'] as String, type: '${j['type'] ?? ''}', severity: '${j['severity'] ?? 'info'}', title: j['title'] as String,
      detail: '${j['detail'] ?? ''}',
      targetKind: t is Map ? t['kind'] as String? : null, targetName: t is Map ? t['name'] as String? : null,
      screen: d is Map ? d['screen'] as String? : null,
      params: d is Map && d['params'] is Map ? Map<String, dynamic>.from(d['params'] as Map) : const {},
      created: j['created'] is int ? j['created'] as int : 0, read: j['read'] == true, muted: j['muted'] == true,
    );
  }
}

/// Counts for the bell badge.
class NotifyCounts {
  final int unread, unreadCritical, latestSeq;
  const NotifyCounts(this.unread, this.unreadCritical, this.latestSeq);
  static NotifyCounts? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null) return null;
    int n(String k) => d[k] is int ? d[k] as int : 0;
    return NotifyCounts(n('unread'), n('unread_critical'), n('latest_seq'));
  }
}

/// One page of the alert list.
class NotificationPage {
  final List<AppEvent> items;
  final String? nextCursor;
  final NotifyCounts counts;
  const NotificationPage(this.items, this.nextCursor, this.counts);
  int get latestSeq => counts.latestSeq;
  static NotificationPage? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['items'] is! List) return null;
    return NotificationPage(
      [for (final e in d['items'] as List) if (AppEvent.tryParse(e) != null) AppEvent.tryParse(e)!],
      d['next_cursor'] as String?, NotifyCounts.tryParse(json)!,
    );
  }
}

/// This phone's notification registration on the panel.
class DeviceReg {
  final bool registered;
  final String provider, minSeverity, pushServer;
  final int generation, pollSeconds;
  final List<String> providers;
  const DeviceReg({this.registered = false, this.provider = '', this.minSeverity = 'info', this.generation = 0, this.pollSeconds = 900, this.providers = const [], this.pushServer = ''});

  /// Instant alerts (panel 6.48.0): the panel wakes this phone through the ntfy app the moment it records an alert.
  bool get instant => registered && provider == 'unifiedpush';
  bool get panelCanInstant => providers.contains('unifiedpush');
  static DeviceReg? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null) return null;
    return DeviceReg(
      registered: d['registered'] == true, provider: '${d['provider'] ?? ''}', minSeverity: '${d['min_severity'] ?? 'info'}',
      generation: d['generation'] is int ? d['generation'] as int : 0, pollSeconds: d['poll_interval_seconds'] is int ? d['poll_interval_seconds'] as int : 900,
      providers: [for (final p in (d['providers_available'] is List ? d['providers_available'] as List : const [])) '$p'],
      pushServer: d['push_server'] is String ? d['push_server'] as String : '',
    );
  }
}

/// What a system notification says. Titles only: details stay in the app.
class NoteText {
  final int id;
  final String title, body;
  const NoteText(this.id, this.title, this.body);
}

String severityWord(String s) => switch (s) { 'critical' => 'Critical', 'warning' => 'Warning', 'ok' => 'Back to normal', _ => 'Info' };

/// A notification ID that stays different per server (Android replaces a notification with the same ID).
int noteId(String serverId, int seq) {
  var h = 0x811C9DC5;
  for (final u in serverId.codeUnits) { h = ((h ^ u) * 0x01000193) & 0xFFFFFFFF; }
  return ((h & 0x7FFF) << 16) | (seq & 0xFFFF);
}

/// Up to three events get one notification each; more are folded into a single summary.
/// With several servers, [serverName] is put in front of every title and [serverId] keeps the IDs apart.
List<NoteText> composeNotes(List<AppEvent> all, {String? serverId, String? serverName}) {
  final events = [for (final e in all) if (!e.muted) e]; // alerts held by a maintenance window never notify (the panel also leaves them out)
  if (events.isEmpty) return const [];
  int id(int seq) => serverId == null ? seq : noteId(serverId, seq);
  String title(String t) => serverName == null ? t : '$serverName: $t';
  if (events.length <= 3) return [for (final e in events) NoteText(id(e.seq), title(e.title), severityWord(e.severity))];
  final crit = events.where((e) => e.critical).length;
  return [NoteText(id(events.last.seq), title('${events.length} new alerts'), crit > 0 ? '$crit critical. Tap to open.' : 'Tap to open.')];
}

/// Where the background check should continue from. If the panel says there is more, continue after the last one we
/// were given; otherwise jump to the newest id (events our filter left out are skipped on purpose).
int nextSeen(NotificationPage page, int seen) {
  if (page.nextCursor != null && page.items.isNotEmpty) return page.items.last.seq;
  return page.latestSeq > seen ? page.latestSeq : seen;
}

/// The newest event number in a wake-up from the panel (`{"v": 1, "seq": N}`), or 0 when it is not one.
/// The content may arrive as text or as bytes, depending on the push library.
int wakeSeq(Object? content) {
  String text;
  if (content is String) {
    text = content;
  } else if (content is List<int>) {
    text = utf8.decode(content, allowMalformed: true);
  } else {
    return 0;
  }
  if (text.length > 500) return 0;
  try {
    final j = jsonDecode(text);
    if (j is Map && j['v'] == 1 && j['seq'] is int && (j['seq'] as int) > 0) return j['seq'] as int;
  } catch (_) {}
  return 0;
}

/// What the notification settings say about how alerts reach this phone.
String deliveryLine(DeviceReg? d, {required bool android}) {
  if (d == null || !d.registered) return 'Off. You only see alerts when you open the app.';
  if (d.instant) return 'On, instant: the ntfy app wakes AdminPanel the moment the panel records an alert${d.pushServer.isEmpty ? '' : ' (through ${d.pushServer})'}.';
  final every = 'On. Checked about every ${d.pollSeconds ~/ 60} minutes.';
  if (!android || !d.panelCanInstant) return every;
  return '$every For instant alerts install the free ntfy app, then close and open AdminPanel.';
}

/// Panel 7.9.87: a system service holds a large share of the memory or keeps growing (service_memory_high), or it
/// cleared (service_memory_normal). Both open that service, where it can be restarted.
bool isServiceMemoryEvent(String type) => type == 'service_memory_high' || type == 'service_memory_normal';
