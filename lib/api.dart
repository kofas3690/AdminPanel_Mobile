import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'backups.dart';
import 'maintenance.dart';
import 'approvals.dart';
import 'distro.dart';
import 'freespace.dart';
import 'vpn.dart';
import 'packages.dart';
import 'panel_update.dart';
import 'snippets.dart';
import 'apt_busy.dart';
import 'release_notes.dart';
import 'fleet_schedule.dart';
import 'clock.dart';
import 'uptime.dart';
import 'hangguard.dart';
import 'setup.dart';
import 'journal.dart';
import 'files.dart';
import 'containers.dart';
import 'stacks.dart';
import 'hub.dart';
import 'installed.dart';
import 'templates.dart';
import 'versions.dart';
import 'power.dart';
import 'cbackups.dart';
import 'offsite.dart';
import 'disks.dart';
import 'restore.dart';
import 'preset_edit.dart';
import 'presets.dart';
import 'push.dart';
import 'temp_access.dart';
import 'records.dart';
import 'models.dart';
import 'signin.dart' show NotMeResult;
import 'panel_port.dart' show PanelPortInfo;
import 'service_memory.dart' show ServiceMemory, ServiceMemoryHistory;
import 'signin_known.dart' show KnownSignins;
import 'disk_forecast.dart' show DiskForecast;
import 'weekly_report.dart' show WeeklyReport;

class ApiError implements Exception {
  final int status;
  final String message;
  final String? requestId; // the panel's X-Request-ID, for finding the problem in its logs
  const ApiError(this.status, this.message, {this.requestId});
  bool get unauthorised => status == 401;
  bool get oldPanel => status == 404; // a panel older than 6.4.0 does not know the v1 paths
  @override
  String toString() => message;
}

/// True when [der] (the certificate the server presented) is the one we paired with.
bool certMatches(List<int> der, String pinnedFingerprint) =>
    sha256.convert(der).toString().toUpperCase() == PairPayload.normaliseFingerprint(pinnedFingerprint);

/// Talks to one panel, and ONLY to the certificate it was paired with.
/// The system trust store is switched off on purpose: the panel uses its own
/// self-signed certificate, and pinning it is what stops an impostor.
class PanelClient {
  final String host;
  final String fingerprint;
  final String? token;
  late final HttpClient _http;
  String? _seen; // fingerprint of the certificate the server last presented
  /// The server's package tool, 'apt' or 'dnf' (panel 7.3.1), known once [capabilities] has been asked. For the words
  /// on screens that suggest a command, such as `sudo dnf install smartmontools`.
  String packageTool = 'apt';

  PanelClient(this.host, this.fingerprint, {this.token}) {
    _http = HttpClient(context: SecurityContext(withTrustedRoots: false))
      ..connectionTimeout = const Duration(seconds: 10)
      ..badCertificateCallback = (X509Certificate c, String h, int p) {
        _seen = sha256.convert(c.der).toString().toUpperCase();
        return certMatches(c.der, fingerprint);
      };
  }

  /// 0.75.6: the fingerprint the panel presented when it was not the pinned one (a new certificate, or someone in
  /// between), else null. Nothing is trusted because of it: see cert_proof.dart.
  String? get certChangedTo {
    final s = _seen;
    return s != null && s != PairPayload.normaliseFingerprint(fingerprint) ? s : null;
  }

  static String _short(String? f) => f == null || f.length < 16 ? '?' : '${f.substring(0, 16)}...';

  Future<dynamic> _send(String method, String path, {Object? body, bool auth = true, Map<String, String>? headers, Duration wait = const Duration(seconds: 30)}) async {
    try {
      final req = await _http.openUrl(method, Uri.parse('https://$host$path')).timeout(const Duration(seconds: 15));
      req.headers.set('Accept', 'application/json');
      if (auth && token != null) req.headers.set('Authorization', 'Bearer $token');
      headers?.forEach((k, v) => req.headers.set(k, v));
      if (body != null) {
        req.headers.contentType = ContentType.json;
        req.add(utf8.encode(jsonEncode(body)));
      }
      final res = await req.close().timeout(wait);
      final text = await res.transform(utf8.decoder).join();
      Object? data;
      try { data = text.isEmpty ? null : jsonDecode(text); } catch (_) { data = null; }
      if (res.statusCode >= 400) {
        throw ApiError(res.statusCode, errorMessage(data) ?? 'The panel answered ${res.statusCode}',
            requestId: res.headers.value('x-request-id'));
      }
      return data;
    } on HandshakeException catch (e) {
      throw ApiError(0, 'Certificate check failed for $host. The panel presented ${_short(_seen)} but the pairing said ${_short(fingerprint)}. (${e.message})');
    } on SocketException catch (e) {
      throw ApiError(0, 'Cannot reach $host (${e.message}). Check the network, VPN and sign-in address list.');
    } on TimeoutException {
      throw const ApiError(0, 'The panel did not answer in time.');
    }
  }

  /// Exchanges the one-time code for a long-lived token.
  Future<Pairing> pair(String code, String deviceName) async {
    final d = await _send('POST', '/api/mobile/pair', body: {'code': code, 'device': deviceName}, auth: false) as Map;
    return Pairing(host, fingerprint, d['token'] as String, d['user'] as String, d['role'] as String,
        d['phone_id'] as String, d['read_only'] == true);
  }

  Future<Summary> summary() async =>
      Summary.fromJson(Map<String, dynamic>.from(await _send('GET', '/api/mobile/summary') as Map));

  /// What this phone may do on this panel. Throws ApiError with [ApiError.oldPanel] on a panel older than 6.4.0.
  Future<Capabilities> capabilities() async {
    final c = Capabilities.tryParse(await _send('GET', '/api/mobile/v1/capabilities'));
    if (c == null) throw const ApiError(0, 'The panel sent an answer this app does not understand. Update the panel and the app.');
    packageTool = c.packageTool;
    return c;
  }

  static const _n = '/api/mobile/v1/notifications';
  static const _b = '/api/mobile/v1/backups';
  static const _m = '/api/mobile/v1/maintenance';
  static const _v1 = '/api/mobile/v1';

  /// One page of the redacted audit log, newest first. Either [range] (1h, 24h, 7d, 30d) or [from] and [to] (Unix seconds).
  Future<AuditPage> audit({String actor = '', String action = '', String result = '', String q = '', String range = '24h', int? from, int? to, String? cursor, int limit = 50}) async {
    final qs = <String, String>{'limit': '$limit'};
    if (actor.isNotEmpty) qs['actor'] = actor;
    if (action.isNotEmpty) qs['action'] = action;
    if (result.isNotEmpty) qs['result'] = result;
    if (q.trim().isNotEmpty) qs['q'] = q.trim();
    if (from != null && to != null) {
      qs['from'] = '$from';
      qs['to'] = '$to';
    } else {
      qs['range'] = range;
    }
    if (cursor != null) qs['cursor'] = cursor;
    final p = AuditPage.tryParse(await _send('GET', '$_v1/audit?${Uri(queryParameters: qs).query}'));
    if (p == null) throw const ApiError(0, 'The panel sent an audit answer this app does not understand.');
    return p;
  }

  Future<Timeline> timeline({required int from, required int to}) async {
    final t = Timeline.tryParse(await _send('GET', '$_v1/timeline?from=$from&to=$to'));
    if (t == null) throw const ApiError(0, 'The panel sent a timeline this app does not understand.');
    return t;
  }

  Future<List<Incident>> incidents() async {
    final l = Incident.parseList(await _send('GET', '$_v1/incidents'));
    if (l == null) throw const ApiError(0, 'The panel sent an incident list this app does not understand.');
    return l;
  }

  Future<MaintOverview> maintenance() async {
    final o = MaintOverview.tryParse(await _send('GET', _m));
    if (o == null) throw const ApiError(0, 'The panel sent a maintenance answer this app does not understand.');
    return o;
  }

  /// Opens a window now ([start] null) or later. [key] makes a retry safe: the panel never creates two windows for one key.
  Future<void> startMaintenance(String key, {required int minutes, String reason = '', bool mute = true, int? start}) =>
      _send('POST', _m, headers: {'Idempotency-Key': key}, body: {'minutes': minutes, 'reason': reason, 'mute': mute, if (start != null) 'start': start});

  /// Ends the window in progress, or cancels a planned one.
  Future<void> endMaintenance(int id, String key) => _send('POST', '$_m/$id/end', headers: {'Idempotency-Key': key});

  /// Which updates start a window by themselves (panel 7.9.59, contract section 48).
  Future<MaintAuto> maintenanceAuto() async {
    final o = MaintAuto.tryParse(await _send('GET', '$_m/auto'));
    if (o == null) throw const ApiError(0, 'The panel sent an answer about updates and maintenance this app does not understand.');
    return o;
  }

  Future<MaintAuto> setMaintenanceAuto(Map<String, bool> body, String key) async {
    final o = MaintAuto.tryParse(await _send('POST', '$_m/auto', headers: {'Idempotency-Key': key}, body: body));
    if (o == null) throw const ApiError(0, 'The panel sent an answer about updates and maintenance this app does not understand.');
    return o;
  }

  static const _a = '/api/mobile/v1/approvals';

  Future<ApprovalsOverview> approvals() async {
    final o = ApprovalsOverview.tryParse(await _send('GET', _a));
    if (o == null) throw const ApiError(0, 'The panel sent an approvals answer this app does not understand.');
    return o;
  }

  /// Asks for [action] (one of [approvalActionNames]) to be approved by a different administrator. [key] makes a retry safe.
  Future<void> requestApproval(String key, String action, {String note = ''}) =>
      _send('POST', _a, headers: {'Idempotency-Key': key}, body: {'action': action, if (note.isNotEmpty) 'note': note});

  /// Approving runs the action on the server right away. The panel refuses your own request.
  Future<void> approve(int id, String key) => _send('POST', '$_a/$id/approve', headers: {'Idempotency-Key': key});
  Future<void> rejectApproval(int id, String key) => _send('POST', '$_a/$id/reject', headers: {'Idempotency-Key': key});
  Future<void> cancelApproval(int id, String key) => _send('POST', '$_a/$id/cancel', headers: {'Idempotency-Key': key});

  Future<void> setApprovalPolicy(String key, {bool? updates, bool? backup}) =>
      _send('PUT', '$_a/policy', headers: {'Idempotency-Key': key}, body: {if (updates != null) 'updates_install': updates, if (backup != null) 'backup_run': backup});

  static const _p = '/api/mobile/v1/presets';
  static const _t = '/api/mobile/v1/temporary';
  static const _push = '/api/mobile/v1/push';

  /// What could give disk space back, and how full the disk is (panel 6.27.0). Read only.
  /// The weekly report: its settings and what it would say now (panel 7.9.94, contract section 55).
  Future<WeeklyReport> weeklyReport() async {
    final o = WeeklyReport.tryParse(await _send('GET', '$_v1/weeklyreport'));
    if (o == null) throw const ApiError(0, 'The panel sent an answer about the weekly report this app does not understand.');
    return o;
  }

  /// [parts]: the chosen parts (panel 7.9.96); null keeps them.
  Future<WeeklyReport> setWeeklyReport(bool enabled, int day, int hour, String key, {List<String>? parts}) async {
    final o = WeeklyReport.tryParse(await _send('PUT', '$_v1/weeklyreport', headers: {'Idempotency-Key': key},
        body: {'enabled': enabled, 'day': day, 'hour': hour, if (parts != null) 'parts': parts}));
    if (o == null) throw const ApiError(0, 'The panel sent an answer about the weekly report this app does not understand.');
    return o;
  }

  /// Sends it now; the channels it went to.
  Future<List<String>> sendWeeklyReport(String key) async {
    final d = envelopeData(await _send('POST', '$_v1/weeklyreport/send', headers: {'Idempotency-Key': key}, body: const {}, wait: const Duration(seconds: 90)));
    final s = d?['sent_to'];
    return s is List ? s.whereType<String>().toList() : const [];
  }

  /// When the main disk would be full at last week's rate (panel 7.9.90, contract section 21).
  Future<DiskForecast> diskForecast() async {
    final o = DiskForecast.tryParse(await _send('GET', '$_v1/freespace/forecast'));
    if (o == null) throw const ApiError(0, 'The panel sent an answer about the disk this app does not understand.');
    return o;
  }

  Future<FreeSpace> freeSpace() async {
    final o = FreeSpace.tryParse(await _send('GET', '$_v1/freespace'));
    if (o == null) throw const ApiError(0, 'The panel sent a free-space answer this app does not understand.');
    return o;
  }

  /// 0.75.8 (panel 7.9.81): one of the safe clean-ups (apt_cache, kits or crash), for administrators on a full phone.
  Future<FreeSpaceCleaned> cleanFreeSpace(String what, String key) async {
    final o = FreeSpaceCleaned.tryParse(await _send('POST', '$_v1/freespace/clean', headers: {'Idempotency-Key': key}, body: {'what': what},
        wait: const Duration(seconds: 200)));
    if (o == null) throw const ApiError(0, 'The panel sent an answer about the clean-up this app does not understand.');
    return o;
  }

  /// The server's Quick VPN: on or off, connected devices and servers, and what is wrong (panel 6.39.0). Read only.
  Future<VpnStatus> vpn() async {
    final o = VpnStatus.tryParse(await _send('GET', '$_v1/vpn'));
    if (o == null) throw const ApiError(0, 'The panel sent a VPN answer this app does not understand.');
    return o;
  }

  /// Software (panel 6.47.0): search, the dry-run plan for a change, and starting it (returns the job id; follow it with [job]).
  /// Is a newer AdminPanel out? (panel 6.51.0). An older panel answers 404, which the caller treats as "nothing to show".
  Future<PanelUpdate> panelUpdate() async {
    final o = PanelUpdate.tryParse(await _send('GET', '$_v1/panel-update'));
    if (o == null) throw const ApiError(0, 'The panel sent an answer this app does not understand.');
    return o;
  }

  /// Update this server from the phone (panel 6.62.0): refresh its package lists, then install its updates. [host] is typed by the person.
  Future<void> runPanelUpdate(String key, String host) =>
      _send('POST', '$_v1/panel-update/run', headers: {'Idempotency-Key': key}, body: {'confirm': host});

  /// How that update is going. Asked again while it runs; the panel restarts during it, so a failed ask is not the end.
  Future<SelfRun> panelUpdateRun() async {
    final o = SelfRun.tryParse(envelopeData(await _send('GET', '$_v1/panel-update/run')));
    if (o == null) throw const ApiError(0, 'The panel sent an answer this app does not understand.');
    return o;
  }

  /// Scheduled updates of this server's servers (panel 6.64.0). An older panel answers 404.
  Future<FleetSchedule> fleetSchedule() async {
    final o = FleetSchedule.tryParse(await _send('GET', '$_v1/fleet-schedule'));
    if (o == null) throw const ApiError(0, 'The panel sent a schedule this app does not understand.');
    return o;
  }

  /// Change it: administrators on a full phone.
  Future<FleetSchedule> setFleetSchedule(String key, {required bool enabled, required String day, required String time}) async {
    final o = FleetSchedule.tryParse(await _send('PUT', '$_v1/fleet-schedule', headers: {'Idempotency-Key': key}, body: {'enabled': enabled, 'day': day, 'time': time}));
    if (o == null) throw const ApiError(0, 'The panel sent a schedule this app does not understand.');
    return o;
  }

  /// The server's clock (panel 6.66.0). Looking only; an older panel answers 404.
  /// The system journal (panel 7.9.46, contract section 44). [start] and [end] (panel clock) zoom in place of [range].
  static String _jq(String range, int priority, String source, String q, int? start, int? end) => [
        if (start != null && end != null) ...['start=$start', 'end=$end'] else 'range=${Uri.encodeQueryComponent(range)}',
        'priority=$priority',
        if (source.isNotEmpty) 'ident=${Uri.encodeQueryComponent(source)}',
        if (q.isNotEmpty) 'q=${Uri.encodeQueryComponent(q)}',
      ].join('&');

  Future<JournalList> journal(String range, {int priority = 6, String source = '', String q = '', int? start, int? end, int lines = 200, String after = ''}) async {
    final o = JournalList.tryParse(await _send('GET', '$_v1/journal?${_jq(range, priority, source, q, start, end)}&lines=$lines'
        '${after.isEmpty ? '' : '&after=${Uri.encodeQueryComponent(after)}'}'));
    if (o == null) throw const ApiError(0, 'The panel sent a journal this app does not understand.');
    return o;
  }

  Future<JournalVolume> journalVolume(String range, {int priority = 6, String source = '', String q = '', int? start, int? end}) async {
    final o = JournalVolume.tryParse(await _send('GET', '$_v1/journal/volume?${_jq(range, priority, source, q, start, end)}'));
    if (o == null) throw const ApiError(0, 'The panel sent a chart this app does not understand.');
    return o;
  }

  Future<JournalDetail> journalEntry(String cursor) async {
    final o = JournalDetail.tryParse(await _send('GET', '$_v1/journal/entry?cursor=${Uri.encodeQueryComponent(cursor)}'));
    if (o == null) throw const ApiError(0, 'The panel sent an entry this app does not understand.');
    return o;
  }

  Future<List<String>> journalSources() async {
    final o = parseSources(await _send('GET', '$_v1/journal/sources'));
    if (o == null) throw const ApiError(0, 'The panel sent sources this app does not understand.');
    return o;
  }

  /// Uptime monitors (panel 7.9.42).
  Future<UptimeList> uptime() async {
    final o = UptimeList.tryParse(await _send('GET', '$_v1/uptime'));
    if (o == null) throw const ApiError(0, 'The panel sent monitors this app does not understand.');
    return o;
  }

  Future<Monitor> uptimeOne(String id) async {
    final o = Monitor.tryParse(envelopeData(await _send('GET', '$_v1/uptime/${Uri.encodeComponent(id)}')));
    if (o == null) throw const ApiError(0, 'The panel sent a monitor this app does not understand.');
    return o;
  }

  Future<UptimeHistory> uptimeHistory(String id, String range) async {
    final o = UptimeHistory.tryParse(await _send('GET', '$_v1/uptime/${Uri.encodeComponent(id)}/history?rng=${Uri.encodeQueryComponent(range)}'));
    if (o == null) throw const ApiError(0, 'The panel sent a history this app does not understand.');
    return o;
  }

  /// Pause or resume a monitor, or check it now (administrators on a full phone); answers the monitor as it is after.
  Future<Monitor> uptimePause(String id, bool paused, String key) async {
    final o = Monitor.tryParse(envelopeData(await _send('POST', '$_v1/uptime/${Uri.encodeComponent(id)}/pause', headers: {'Idempotency-Key': key}, body: {'paused': paused})));
    if (o == null) throw const ApiError(0, 'The panel sent an answer this app does not understand.');
    return o;
  }

  /// Maintenance windows (panel 7.9.50, contract section 45).
  Future<UptimeWindows> uptimeMaintenance() async {
    final o = UptimeWindows.tryParse(await _send('GET', '$_v1/uptime/maintenance'));
    if (o == null) throw const ApiError(0, 'The panel sent maintenance windows this app does not understand.');
    return o;
  }

  /// Start a maintenance window now, for [minutes], for [monitors] (none: all of them).
  Future<UptimeWindow> uptimeMaintStart(String title, int minutes, List<String> monitors, String key) async {
    final o = UptimeWindow.tryParse(envelopeData(await _send('POST', '$_v1/uptime/maintenance', headers: {'Idempotency-Key': key},
        body: {'title': title, 'minutes': minutes, 'monitors': monitors})));
    if (o == null) throw const ApiError(0, 'The panel sent an answer this app does not understand.');
    return o;
  }

  Future<UptimeWindow> uptimeMaintEnd(String id, String key) async {
    final o = UptimeWindow.tryParse(envelopeData(await _send('POST', '$_v1/uptime/maintenance/${Uri.encodeComponent(id)}/end', headers: {'Idempotency-Key': key})));
    if (o == null) throw const ApiError(0, 'The panel sent an answer this app does not understand.');
    return o;
  }

  Future<Monitor> uptimeCheck(String id, String key) async {
    final o = Monitor.tryParse(envelopeData(await _send('POST', '$_v1/uptime/${Uri.encodeComponent(id)}/check', headers: {'Idempotency-Key': key}, wait: const Duration(seconds: 60))));
    if (o == null) throw const ApiError(0, 'The panel sent an answer this app does not understand.');
    return o;
  }

  /// The setup checklist (panel 7.9.66, contract section 49). fresh: check again instead of a reading up to a minute old.
  Future<SetupList> setup({bool fresh = false}) async {
    final o = SetupList.tryParse(await _send('GET', '$_v1/setup${fresh ? '?fresh=1' : ''}'));
    if (o == null) throw const ApiError(0, 'The panel sent a setup list this app does not understand.');
    return o;
  }

  // ---- The File manager (panel 7.9.129, contract section 60) ----
  static const _fm = '/api/mobile/v1/files';
  static String _fq(String account, Map<String, String> q) => Uri(queryParameters: {'account': account, ...q}).query;
  static T _known<T>(T? v) => v ?? (throw const ApiError(0, 'The panel sent a File manager answer this app does not understand.'));

  Future<List<FileAccount>> fileAccounts() async => _known(FileAccount.listFrom(await _send('GET', '$_fm/accounts')));

  Future<FileAccount> fileConnect(String account, String password) async =>
      _known(FileAccount.fromConnect(await _send('POST', '$_fm/connect', body: {'account': account, 'password': password})));

  Future<void> fileDisconnect(String account) => _send('POST', '$_fm/disconnect', body: {'account': account});

  Future<void> fileSudo(String account, bool on, {String password = ''}) =>
      _send('POST', '$_fm/sudo', body: {'account': account, 'on': on, 'password': password});

  Future<FileList> fileList(String account, String path, {String q = ''}) async =>
      _known(FileList.tryParse(await _send('GET', '$_fm/list?${_fq(account, {'path': path, if (q.isNotEmpty) 'q': q})}')));

  Future<FileText> fileRead(String account, String path) async =>
      _known(FileText.tryParse(await _send('GET', '$_fm/read?${_fq(account, {'path': path})}')));

  Future<FileTail> fileTail(String account, String path) async =>
      _known(FileTail.tryParse(await _send('GET', '$_fm/tail?${_fq(account, {'path': path})}')));

  Future<FileSaved> fileWrite(String account, String path, String text, String version, {bool force = false}) async => _known(FileSaved.tryParse(
      await _send('PUT', '$_fm/write', body: {'account': account, 'path': path, 'text': text, 'version': version, 'force': force}, wait: const Duration(seconds: 120))));

  Future<FileReloaded> fileReload(String account, String path) async => _known(FileReloaded.tryParse(
      await _send('POST', '$_fm/reload', body: {'account': account, 'path': path}, wait: const Duration(seconds: 120))));

  Future<void> fileNew(String account, String path, bool folder, String key) =>
      _send('POST', '$_fm/new', body: {'account': account, 'path': path, 'folder': folder}, headers: {'Idempotency-Key': key});

  Future<void> fileRename(String account, String path, String name, String key) =>
      _send('POST', '$_fm/rename', body: {'account': account, 'path': path, 'name': name}, headers: {'Idempotency-Key': key});

  Future<List<FileVersion>> fileVersions(String account, String path) async =>
      _known(FileVersion.listFrom(await _send('GET', '$_fm/versions?${_fq(account, {'path': path})}')));

  Future<FileDiff> fileVersionDiff(String account, String path, String id) async =>
      _known(FileDiff.tryParse(await _send('GET', '$_fm/versions/diff?${_fq(account, {'path': path, 'id': id})}')));

  Future<String> fileVersionText(String account, String path, String id) async {
    final t = envelopeData(await _send('GET', '$_fm/versions/text?${_fq(account, {'path': path, 'id': id})}'))?['text'];
    return _known(t is String ? t : null);
  }

  Future<BinPut> fileBinPut(String account, List<String> paths, String key) async => _known(BinPut.tryParse(await _send('POST', '$_fm/bin/put',
      body: {'account': account, 'paths': paths}, headers: {'Idempotency-Key': key}, wait: const Duration(seconds: 300))));

  Future<BinList> fileBin(String account) async =>
      _known(BinList.tryParse(await _send('GET', '$_fm/bin?${_fq(account, const {})}', wait: const Duration(seconds: 60))));

  Future<BinRestored> fileBinRestore(String account, List<BinItem> items, bool rename, String key) async => _known(BinRestored.tryParse(
      await _send('POST', '$_fm/bin/restore', body: {'account': account, 'items': [for (final i in items) i.ref], 'rename': rename},
          headers: {'Idempotency-Key': key}, wait: const Duration(seconds: 300))));

  /// The Hang guard (panel 7.9.57, contract section 47).
  Future<HangGuard> hangGuard() async {
    final o = HangGuard.tryParse(await _send('GET', '$_v1/hangguard'));
    if (o == null) throw const ApiError(0, 'The panel sent a Hang guard answer this app does not understand.');
    return o;
  }

  /// Turn one protection on or off ([item]: earlyoom, restart, journal), or all recommended ones ([item] null).
  Future<HangGuard> hangGuardSet(String? item, bool on, String key) async {
    final o = HangGuard.tryParse(await _send('POST', item == null ? '$_v1/hangguard/recommended' : '$_v1/hangguard/$item',
        headers: {'Idempotency-Key': key}, body: item == null ? <String, Object>{} : {'on': on}, wait: const Duration(seconds: 90)));
    if (o == null) throw const ApiError(0, 'The panel sent a Hang guard answer this app does not understand.');
    return o;
  }

  Future<ClockHealth> clock() async {
    final o = ClockHealth.tryParse(await _send('GET', '$_v1/clock'));
    if (o == null) throw const ApiError(0, 'The panel sent an answer about the clock this app does not understand.');
    return o;
  }

  /// Time servers beside the system's own (panel 7.9.36, administrators on a full phone); an empty list goes back to the system's own.
  /// The server waits up to 20 seconds for one to answer.
  Future<ClockServersSet> setClockServers(List<String> servers, String key) async {
    final o = ClockServersSet.tryParse(await _send('POST', '$_v1/clock/servers', headers: {'Idempotency-Key': key}, body: {'servers': servers}, wait: const Duration(seconds: 60)));
    if (o == null) throw const ApiError(0, 'The panel sent an answer about the time servers this app does not understand.');
    return o;
  }

  /// The panel's own port, and the old one after a move (panel 7.9.83, contract section 53).
  Future<PanelPortInfo> panelPort() async {
    final o = PanelPortInfo.tryParse(await _send('GET', '$_v1/panelport'));
    if (o == null) throw const ApiError(0, 'The panel sent an answer about its port this app does not understand.');
    return o;
  }

  /// Close the panel's old port now (administrators on a full phone; never from the old port itself).
  Future<PanelPortInfo> closeOldPanelPort(String key) async {
    final o = PanelPortInfo.tryParse(await _send('POST', '$_v1/panelport/close-old', headers: {'Idempotency-Key': key}, body: const {}, wait: const Duration(seconds: 120)));
    if (o == null) throw const ApiError(0, 'The panel sent an answer about its port this app does not understand.');
    return o;
  }

  /// Where this phone's account has signed in from (panel 7.9.89, contract section 54).
  Future<KnownSignins> knownSignins({String? account}) async {
    final o = KnownSignins.tryParse(await _send('GET', '$_v1/signins/known${account == null ? '' : '?account=${Uri.encodeQueryComponent(account)}'}'));
    if (o == null) throw const ApiError(0, 'The panel sent an answer this app does not understand.');
    return o;
  }

  /// Forget one address or browser ([kind] 'address' or 'browser'): the next sign-in from it gets a notice again.
  Future<KnownSignins> forgetKnownSignin(String kind, String value, String key, {String? account}) async {
    final o = KnownSignins.tryParse(await _send('POST', '$_v1/signins/known/forget', headers: {'Idempotency-Key': key},
        body: {'kind': kind, 'value': value, if (account != null) 'account': account}));
    if (o == null) throw const ApiError(0, 'The panel sent an answer this app does not understand.');
    return o;
  }

  /// End a web session that is still signed in, from the recent sign-ins (panel 7.9.97, contract section 54).
  Future<KnownSignins> endSignin(String id, String key, {String? account}) async {
    final o = KnownSignins.tryParse(await _send('POST', '$_v1/signins/end', headers: {'Idempotency-Key': key}, body: {'id': id, if (account != null) 'account': account}));
    if (o == null) throw const ApiError(0, 'The panel sent an answer this app does not understand.');
    return o;
  }

  /// "Not me" for a new sign-in (panel 7.9.77, contract section 51): signs that session out.
  Future<NotMeResult> notMe(String eventId, String key) async {
    final o = NotMeResult.tryParse(await _send('POST', '$_v1/signins/not-me', headers: {'Idempotency-Key': key}, body: {'event': eventId}));
    if (o == null) throw const ApiError(0, 'The panel sent an answer this app does not understand.');
    return o;
  }

  /// Set the server's clock to the phone's own clock (panel 7.9.74, administrators on a full phone), as the web's Fix the
  /// clock: [nowMs] is this phone's time in milliseconds. Closer than a minute it answers 409 and changes nothing.
  Future<ClockSet> setClockFromPhone(int nowMs, String key) async {
    final o = ClockSet.tryParse(await _send('POST', '$_v1/clock/set', headers: {'Idempotency-Key': key}, body: {'now': nowMs}, wait: const Duration(seconds: 60)));
    if (o == null) throw const ApiError(0, 'The panel sent an answer about the clock this app does not understand.');
    return o;
  }

  /// Restart network time (`resync`) or set the clock from the hardware clock (`from-rtc`): operators and administrators on a full phone.
  Future<ClockFixed> fixClock(String action, String key) async {
    final o = ClockFixed.tryParse(await _send('POST', '$_v1/clock/fix', headers: {'Idempotency-Key': key}, body: {'action': action}, wait: const Duration(seconds: 60)));
    if (o == null) throw const ApiError(0, 'The panel sent an answer about the clock this app does not understand.');
    return o;
  }

  /// Docker containers (panel 6.79.0). [stats] adds live CPU and memory, which takes the server about 2 seconds.
  Future<ContainerList> containers({bool stats = false}) async {
    final o = ContainerList.tryParse(await _send('GET', '$_v1/containers${stats ? '?stats=1' : ''}'));
    if (o == null) throw const ApiError(0, 'The panel sent an answer about containers this app does not understand.');
    return o;
  }

  /// One container. Only the names of its variables come, never their values.
  Future<ContainerDetail> container(String id) async {
    final o = ContainerDetail.tryParse(await _send('GET', '$_v1/containers/${Uri.encodeComponent(id)}'));
    if (o == null) throw const ApiError(0, 'The panel sent an answer about this container this app does not understand.');
    return o;
  }

  /// Its last [tail] lines (100, 300 or 1000), or only the lines after [since] (seconds) for following it.
  Future<ContainerLog> containerLog(String id, {int tail = 300, int since = 0}) async {
    final o = ContainerLog.tryParse(await _send('GET', '$_v1/containers/${Uri.encodeComponent(id)}/logs?tail=$tail${since > 0 ? '&since=$since' : ''}',
        wait: const Duration(seconds: 75)));
    if (o == null) throw const ApiError(0, 'The panel sent a log this app does not understand.');
    return o;
  }

  /// Start, stop or restart: operators and administrators on a full phone.
  Future<ContainerActed> containerAction(String id, String action, String key) async {
    final o = ContainerActed.tryParse(await _send('POST', '$_v1/containers/${Uri.encodeComponent(id)}/action',
        headers: {'Idempotency-Key': key}, body: {'action': action}, wait: const Duration(seconds: 110)));
    if (o == null) throw const ApiError(0, 'The panel sent an answer this app does not understand.');
    return o;
  }

  /// A container's resource history over [range] (1h, 6h, 24h or 7d; panel 7.9.27).
  Future<ContainerHistory> containerHistory(String id, String range) async {
    final o = ContainerHistory.tryParse(await _send('GET', '$_v1/containers/${Uri.encodeComponent(id)}/history?rng=${Uri.encodeQueryComponent(range)}'));
    if (o == null) throw const ApiError(0, 'The panel sent a history this app does not understand.');
    return o;
  }

  /// Change when a container runs ([schedule]: a systemd calendar time), or end its schedule ("off"); panel 7.9.27,
  /// administrators on a full phone.
  /// A scheduled job's time limit (minutes, 0: none) and retries (panel 7.9.37); answers like [containerSchedule].
  Future<ContainerScheduled> containerJobLimits(String id, {required int timeout, required int retries, required int retryWait, required String key}) async {
    final o = ContainerScheduled.tryParse(await _send('POST', '$_v1/containers/${Uri.encodeComponent(id)}/joblimits',
        headers: {'Idempotency-Key': key}, body: {'timeout': timeout, 'retries': retries, 'retry_wait': retryWait}, wait: const Duration(seconds: 100)));
    if (o == null) throw const ApiError(0, 'The panel sent an answer this app does not understand.');
    return o;
  }

  Future<ContainerScheduled> containerSchedule(String id, String schedule, String key) async {
    final o = ContainerScheduled.tryParse(await _send('POST', '$_v1/containers/${Uri.encodeComponent(id)}/schedule',
        headers: {'Idempotency-Key': key}, body: {'schedule': schedule}, wait: const Duration(seconds: 100)));
    if (o == null) throw const ApiError(0, 'The panel sent an answer this app does not understand.');
    return o;
  }

  /// Recreate a container with the newest version of its image (panel 7.9.28, administrators on a full phone): starts a
  /// job on the server; follow it with [containerJob].
  Future<String> containerRecreate(String id, String key) async {
    final j = recreateStarted(await _send('POST', '$_v1/containers/${Uri.encodeComponent(id)}/recreate',
        headers: {'Idempotency-Key': key}, wait: const Duration(seconds: 60)));
    if (j == null) throw const ApiError(0, 'The panel sent an answer this app does not understand.');
    return j;
  }

  /// Newer versions of each container's image (panel 7.9.107): [refresh] asks Docker Hub again.
  Future<ContainerVersions> containerVersions({bool refresh = false}) async {
    final o = ContainerVersions.tryParse(await _send('GET', '$_v1/containers/versions${refresh ? '?refresh=true' : ''}', wait: const Duration(seconds: 75)));
    if (o == null) throw const ApiError(0, 'The panel sent versions this app does not understand.');
    return o;
  }

  /// Change a container to another version (tag) of its image: a job, followed with [containerJob].
  Future<String> containerChangeVersion(String id, String tag, String key) async {
    if (!versionTagRe.hasMatch(tag)) throw const ApiError(0, 'That is not a version.');
    final j = recreateStarted(await _send('POST', '$_v1/containers/${Uri.encodeComponent(id)}/version',
        headers: {'Idempotency-Key': key}, body: {'tag': tag}, wait: const Duration(seconds: 60)));
    if (j == null) throw const ApiError(0, 'The panel sent an answer this app does not understand.');
    return j;
  }

  Future<RecreateJob> containerJob(String id) async {
    final o = RecreateJob.tryParse(await _send('GET', '$_v1/containers/jobs/${Uri.encodeComponent(id)}'));
    if (o == null) throw const ApiError(0, 'The panel sent an answer about the job this app does not understand.');
    return o;
  }

  /// The runs of a container on a schedule, newest first (panel 7.9.30).
  Future<JobRuns> containerRuns(String id) async {
    final o = JobRuns.tryParse(await _send('GET', '$_v1/containers/${Uri.encodeComponent(id)}/runs'));
    if (o == null) throw const ApiError(0, 'The panel sent runs this app does not understand.');
    return o;
  }

  /// What one run wrote: its last 500 lines (panel 7.9.30).
  Future<RunLog> containerRunLog(String id, String run) async {
    final o = RunLog.tryParse(await _send('GET', '$_v1/containers/${Uri.encodeComponent(id)}/runs/${Uri.encodeComponent(run)}'));
    if (o == null) throw const ApiError(0, 'The panel sent a run this app does not understand.');
    return o;
  }

  /// Update all (panel 7.9.33): every container and stack with a newer image, one after another, each watched and rolled
  /// back if it does not stay up. Administrators on a full phone.
  Future<UpdateAllProgress> containerUpdateAll(String key) async {
    final o = UpdateAllProgress.tryParse(await _send('POST', '$_v1/containers/update-all', headers: {'Idempotency-Key': key}, wait: const Duration(seconds: 60)));
    if (o == null) throw const ApiError(0, 'The panel sent an answer this app does not understand.');
    return o;
  }

  /// The progress of the last update run (panel 7.9.33).
  Future<UpdateAllProgress> containerUpdateAllProgress() async {
    final o = UpdateAllProgress.tryParse(await _send('GET', '$_v1/containers/update-all'));
    if (o == null) throw const ApiError(0, 'The panel sent an answer this app does not understand.');
    return o;
  }

  /// Stacks (panel 6.89.0): administrators on a full phone. The compose file never comes.
  Future<StackList> stacks() async {
    final o = StackList.tryParse(await _send('GET', '$_v1/stacks', wait: const Duration(seconds: 75)));
    if (o == null) throw const ApiError(0, 'The panel sent an answer about stacks this app does not understand.');
    return o;
  }

  /// A stack's log, all its services together: the last [tail] lines, or only those after [since] (seconds).
  Future<StackLog> stackLog(String name, {int tail = 300, int since = 0}) async {
    final o = StackLog.tryParse(await _send('GET', '$_v1/stacks/${Uri.encodeComponent(name)}/logs?tail=$tail${since > 0 ? '&since=$since' : ''}',
        wait: const Duration(seconds: 75)));
    if (o == null) throw const ApiError(0, 'The panel sent a log this app does not understand.');
    return o;
  }

  /// Deploy, update or take down: starts a job on the server; follow it with [stackJob].
  Future<StackActed> stackAction(String name, String action, String key) async {
    final o = StackActed.tryParse(await _send('POST', '$_v1/stacks/${Uri.encodeComponent(name)}/action',
        headers: {'Idempotency-Key': key}, body: {'action': action}, wait: const Duration(seconds: 60)));
    if (o == null) throw const ApiError(0, 'The panel sent an answer this app does not understand.');
    return o;
  }

  Future<StackJob> stackJob(String id) async {
    final o = StackJob.tryParse(await _send('GET', '$_v1/stacks/jobs/${Uri.encodeComponent(id)}'));
    if (o == null) throw const ApiError(0, 'The panel sent an answer about the job this app does not understand.');
    return o;
  }

  /// Container and stack backups (panel 6.95.0): the backups of one container or stack, and the schedule's state.
  Future<CBackupOverview> containerBackups(String kind, String name) async {
    final o = CBackupOverview.tryParse(await _send('GET', '$_v1/container-backups?kind=${Uri.encodeQueryComponent(kind)}&name=${Uri.encodeQueryComponent(name)}',
        wait: const Duration(seconds: 60)));
    if (o == null) throw const ApiError(0, 'The panel sent an answer this app does not understand.');
    return o;
  }

  /// Back up now: a job to follow.
  Future<String> containerBackupRun(String kind, String name, bool stop, String key) async {
    final j = cbackupJobId(await _send('POST', '$_v1/container-backups/run', headers: {'Idempotency-Key': key}, body: {'kind': kind, 'name': name, 'stop': stop}));
    if (j == null) throw const ApiError(0, 'The panel sent an answer this app does not understand.');
    return j;
  }

  /// Put back: [confirm] is the container's or stack's name, typed by the person. A job to follow.
  Future<String> containerBackupRestore(String file, String confirm, String key) async {
    final j = cbackupJobId(await _send('POST', '$_v1/container-backups/restore', headers: {'Idempotency-Key': key}, body: {'file': file, 'confirm': confirm}));
    if (j == null) throw const ApiError(0, 'The panel sent an answer this app does not understand.');
    return j;
  }

  Future<CBackupJob> containerBackupJob(String id) async {
    final o = CBackupJob.tryParse(await _send('GET', '$_v1/container-backups/jobs/${Uri.encodeComponent(id)}'));
    if (o == null) throw const ApiError(0, 'The panel sent an answer about the job this app does not understand.');
    return o;
  }

  /// The copy to another server (panel 7.0.0): its state and the last copies.
  Future<OffsiteOverview> offsite() async {
    final o = OffsiteOverview.tryParse(await _send('GET', '$_v1/offsite', wait: const Duration(seconds: 60)));
    if (o == null) throw const ApiError(0, 'The panel sent an answer this app does not understand.');
    return o;
  }

  /// Copy now: a job to follow.
  Future<String> offsiteRun(String key) async {
    final j = offsiteJobId(await _send('POST', '$_v1/offsite/run', headers: {'Idempotency-Key': key}, wait: const Duration(seconds: 60)));
    if (j == null) throw const ApiError(0, 'The panel sent an answer this app does not understand.');
    return j;
  }

  Future<OffsiteJob> offsiteJob(String id) async {
    final o = OffsiteJob.tryParse(await _send('GET', '$_v1/offsite/jobs/${Uri.encodeComponent(id)}'));
    if (o == null) throw const ApiError(0, 'The panel sent an answer about the job this app does not understand.');
    return o;
  }

  /// Restart and shut down (panel 6.93.0): what may be done from this phone, and whether an update or a request is waiting.
  Future<PowerState> power() async {
    final o = PowerState.tryParse(await _send('GET', '$_v1/power'));
    if (o == null) throw const ApiError(0, 'The panel sent an answer this app does not understand.');
    return o;
  }

  /// Restart or shut down at once (an administrator's full phone, when the web panel allows it). [host] is typed by the person.
  Future<PowerStarted> powerNow(String action, String host, String key) async {
    final o = PowerStarted.tryParse(await _send('POST', '$_v1/power/$action', headers: {'Idempotency-Key': key}, body: {'confirm': host}));
    if (o == null) throw const ApiError(0, 'The panel sent an answer this app does not understand.');
    return o;
  }

  /// App templates (panel 6.90.0): administrators on a full phone.
  Future<TemplateList> templates() async {
    final o = TemplateList.tryParse(await _send('GET', '$_v1/templates', wait: const Duration(seconds: 75)));
    if (o == null) throw const ApiError(0, 'The panel sent templates this app does not understand.');
    return o;
  }

  /// One template, filled in for this server, with a free name to suggest.
  Future<TemplateDetail> template(String id) async {
    final o = TemplateDetail.tryParse(await _send('GET', '$_v1/templates/${Uri.encodeComponent(id)}', wait: const Duration(seconds: 75)));
    if (o == null) throw const ApiError(0, 'The panel sent a template this app does not understand.');
    return o;
  }

  /// Start it as a container: [ports] one (host port, who can reach it) per template port, in order; [env] values to set.
  Future<TemplateStarted> templateRun(String id, String name, List<(int, String)> ports, Map<String, String> env, String key) async {
    final o = TemplateStarted.tryParse(await _send('POST', '$_v1/templates/${Uri.encodeComponent(id)}/run', headers: {'Idempotency-Key': key},
        body: {'name': name, 'ports': [for (final p in ports) {'host': p.$1, 'ip': p.$2}], 'env': env}, wait: const Duration(seconds: 60)));
    if (o == null) throw const ApiError(0, 'The panel sent an answer this app does not understand.');
    return o;
  }

  /// Make it a stack (written, checked and saved on the server) and deploy it. A stack name in use is refused.
  Future<TemplateStarted> templateStack(String id, String name, String key) async {
    final o = TemplateStarted.tryParse(await _send('POST', '$_v1/templates/${Uri.encodeComponent(id)}/stack', headers: {'Idempotency-Key': key},
        body: {'name': name}, wait: const Duration(seconds: 120)));
    if (o == null) throw const ApiError(0, 'The panel sent an answer this app does not understand.');
    return o;
  }

  Future<TemplateJob> templateJob(String id) async {
    final o = TemplateJob.tryParse(await _send('GET', '$_v1/templates/jobs/${Uri.encodeComponent(id)}'));
    if (o == null) throw const ApiError(0, 'The panel sent an answer about the job this app does not understand.');
    return o;
  }

  /// The app store's Installed tab (panel 7.9.108, contract section 58): every container as the store shows it.
  Future<InstalledApps> storeInstalled() async {
    final o = InstalledApps.tryParse(await _send('GET', '$_v1/templates/installed', wait: const Duration(seconds: 40)));
    if (o == null) throw const ApiError(0, 'The panel sent installed apps this app does not understand.');
    return o;
  }

  /// Update all on the Installed tab (panel 7.9.109, contract section 59): what it would do.
  Future<UpdatePlan> updateAllPlan() async {
    final o = UpdatePlan.tryParse(await _send('GET', '$_v1/templates/update-all', wait: const Duration(seconds: 40)));
    if (o == null) throw const ApiError(0, 'The panel sent a plan this app does not understand.');
    return o;
  }

  /// Starts Update all for these apps (keys from the plan): its job, followed with [updateAllRun].
  Future<String> updateAllStart(List<String> keys, String key) async {
    final j = recreateStarted(await _send('POST', '$_v1/templates/update-all', headers: {'Idempotency-Key': key}, body: {'keys': keys},
        wait: const Duration(seconds: 60)));
    if (j == null) throw const ApiError(0, 'The panel sent an answer this app does not understand.');
    return j;
  }

  Future<UpdateAllRun> updateAllRun(String id) async {
    final o = UpdateAllRun.tryParse(await _send('GET', '$_v1/templates/update-all/${Uri.encodeComponent(id)}'));
    if (o == null) throw const ApiError(0, 'The panel sent an answer about Update all this app does not understand.');
    return o;
  }

  // ---- the app store's Docker Hub (panel 7.9.105, contract section 56): administrators on a full phone ----
  Future<HubBrowse> hubBrowse() async {
    final o = HubBrowse.tryParse(await _send('GET', '$_v1/hub/browse', wait: const Duration(seconds: 75)));
    if (o == null) throw const ApiError(0, 'The panel sent Docker Hub images this app does not understand.');
    return o;
  }

  Future<HubSearch> hubSearch(String q, {int page = 1}) async {
    final o = HubSearch.tryParse(await _send('GET', '$_v1/hub/search?q=${Uri.encodeQueryComponent(q)}&page=$page', wait: const Duration(seconds: 40)));
    if (o == null) throw const ApiError(0, 'The panel sent search results this app does not understand.');
    return o;
  }

  Future<HubTags> hubTags(String repo, {int page = 1}) async {
    final o = HubTags.tryParse(await _send('GET', '$_v1/hub/tags?repo=${Uri.encodeQueryComponent(repo)}&page=$page', wait: const Duration(seconds: 40)));
    if (o == null) throw const ApiError(0, 'The panel sent versions this app does not understand.');
    return o;
  }

  /// Download one version ([image] is docker.io/NAME:TAG); the job to follow with [templateJob]-like [hubJob].
  Future<TemplateStarted> hubPull(String image, String key) async {
    if (!hubImageRe.hasMatch(image)) throw const ApiError(0, 'Not an image from Docker Hub.');
    final o = TemplateStarted.tryParse(await _send('POST', '$_v1/hub/pull', headers: {'Idempotency-Key': key}, body: {'image': image}, wait: const Duration(seconds: 60)));
    if (o == null) throw const ApiError(0, 'The panel sent an answer this app does not understand.');
    return o;
  }

  /// What the downloaded image declares (its ports and folders), and a free name.
  Future<HubImageInfo> hubImage(String image) async {
    final o = HubImageInfo.tryParse(await _send('GET', '$_v1/hub/image?image=${Uri.encodeQueryComponent(image)}', wait: const Duration(seconds: 90)));
    if (o == null) throw const ApiError(0, 'The panel sent an answer about the image this app does not understand.');
    return o;
  }

  /// Start it: [ports] (host, container, proto, who can reach it), [volumes] the folders inside the container to keep.
  Future<TemplateStarted> hubRun(String image, String name, List<(int, int, String, String)> ports, List<String> volumes, Map<String, String> env, String key) async {
    if (!hubImageRe.hasMatch(image)) throw const ApiError(0, 'Not an image from Docker Hub.');
    final o = TemplateStarted.tryParse(await _send('POST', '$_v1/hub/run', headers: {'Idempotency-Key': key}, body: {
      'image': image, 'name': name, 'volumes': volumes, 'env': env,
      'ports': [for (final p in ports) {'host': p.$1, 'container': p.$2, 'proto': p.$3, 'ip': p.$4}],
    }, wait: const Duration(seconds: 60)));
    if (o == null) throw const ApiError(0, 'The panel sent an answer this app does not understand.');
    return o;
  }

  Future<TemplateJob> hubJob(String id) async {
    final o = TemplateJob.tryParse(await _send('GET', '$_v1/hub/jobs/${Uri.encodeComponent(id)}'));
    if (o == null) throw const ApiError(0, 'The panel sent an answer about the job this app does not understand.');
    return o;
  }

  /// An app's logo (a small PNG), or null when the panel has none to send.
  Future<Uint8List?> containerLogo(String name) async => logoPng(await _send('GET', '$_v1/containers/logo/${Uri.encodeComponent(name)}'));

  /// Release notes (panel 6.60.0): what is new since this server's version. Looking only; an older panel answers 404.
  Future<ReleaseNotes> releaseNotes() async {
    final o = ReleaseNotes.tryParse(await _send('GET', '$_v1/release-notes'));
    if (o == null) throw const ApiError(0, 'The panel sent release notes this app does not understand.');
    return o;
  }

  /// Who is holding apt (panel 6.57.0). Looking only. An older panel answers 404, which the caller treats as "nothing to show".
  Future<AptBusy> aptBusy() async {
    final o = AptBusy.tryParse(await _send('GET', '$_v1/apt-busy'));
    if (o == null) throw const ApiError(0, 'The panel sent an answer about apt this app does not understand.');
    return o;
  }

  /// Disk health (panel 6.55.0): the last SMART reading. Looking only.
  Future<DiskReport> disks() async {
    final o = DiskReport.tryParse(await _send('GET', '$_v1/disks'));
    if (o == null) throw const ApiError(0, 'The panel sent a disk health answer this app does not understand.');
    return o;
  }

  /// Your Terminal snippets (panel 6.54.0), to look at and copy.
  Future<List<Snippet>> snippets() async {
    final o = parseSnippets(await _send('GET', '$_v1/snippets'));
    if (o == null) throw const ApiError(0, 'The panel sent a snippets answer this app does not understand.');
    return o;
  }

  Future<PackageSearch> searchPackages(String q) async {
    final o = PackageSearch.tryParse(await _send('GET', '$_v1/packages?q=${Uri.encodeQueryComponent(q)}'));
    if (o == null) throw const ApiError(0, 'The panel sent a software answer this app does not understand.');
    return o;
  }

  Future<PackagePlan> packagePlan(String action, String name) async {
    final o = PackagePlan.tryParse(await _send('GET', '$_v1/packages/plan?action=$action&name=${Uri.encodeQueryComponent(name)}', wait: const Duration(seconds: 100)));
    if (o == null) throw const ApiError(0, 'The panel sent a plan this app does not understand.');
    return o;
  }

  Future<String> runPackage(String key, String action, String name) async {
    final d = envelopeData(await _send('POST', '$_v1/packages/run', headers: {'Idempotency-Key': key}, body: {'action': action, 'name': name}));
    final id = d == null ? '' : '${d['id'] ?? ''}';
    if (id.isEmpty) throw const ApiError(0, 'The panel did not say which job it started.');
    return id;
  }

  Future<PresetsOverview> presets() async {
    final o = PresetsOverview.tryParse(await _send('GET', _p));
    if (o == null) throw const ApiError(0, 'The panel sent a presets answer this app does not understand.');
    return o;
  }

  /// Runs the preset the administrator defined under [id]. No command text is ever sent. [key] makes a retry safe.
  Future<PresetResult> runPreset(String id, String key) async {
    final r = PresetResult.tryParse(await _send('POST', '$_p/${Uri.encodeComponent(id)}/run', headers: {'Idempotency-Key': key}));
    if (r == null) throw const ApiError(0, 'The panel sent a preset result this app does not understand.');
    return r;
  }

  /// The full presets, commands included (panel 6.24.0; administrators on a full phone, when switched on in the web panel).
  Future<ManagedPresets> managePresets() async {
    final o = ManagedPresets.tryParse(await _send('GET', '$_p/manage'));
    if (o == null) throw const ApiError(0, 'The panel sent a presets answer this app does not understand.');
    return o;
  }

  /// Replaces the whole list. The panel checks every entry again and says in words what it refuses. [key] makes a retry safe.
  Future<void> savePresets(List<ManagedPreset> list, String key) =>
      _send('PUT', '$_p/manage', headers: {'Idempotency-Key': key}, body: {'presets': [for (final p in list) p.toJson()]});

  /// The server's distribution name and logo (panel 6.20.0). Null when the panel is older or answers something unexpected.
  Future<DistroInfo?> distro() async => DistroInfo.tryParse(await _send('GET', '$_v1/distro'));

  Future<PushInfo> pushInfo() async {
    final o = PushInfo.tryParse(await _send('GET', _push));
    if (o == null) throw const ApiError(0, 'The panel sent a push answer this app does not understand.');
    return o;
  }

  /// Asks the panel to send one test message through the push server. [key] makes a retry safe.
  Future<void> sendPushTest(String key) => _send('POST', '$_push/test', headers: {'Idempotency-Key': key});

  Future<TempOverview> tempAccess() async {
    final o = TempOverview.tryParse(await _send('GET', _t));
    if (o == null) throw const ApiError(0, 'The panel sent a temporary-access answer this app does not understand.');
    return o;
  }

  /// Makes a read-only pairing QR that works once and ends by itself [minutes] after the other phone pairs.
  Future<TempCreated> createTempAccess(String key, {required int minutes, String name = '', String address = ''}) async {
    final r = TempCreated.tryParse(await _send('POST', _t, headers: {'Idempotency-Key': key}, body: {'minutes': minutes, if (name.isNotEmpty) 'name': name, if (address.isNotEmpty) 'address': address}));
    if (r == null) throw const ApiError(0, 'The panel sent a pairing code this app does not understand.');
    return r;
  }

  Future<void> revokeTempAccess(String id, String key) => _send('POST', '$_t/${Uri.encodeComponent(id)}/revoke', headers: {'Idempotency-Key': key});

  /// Running services that need [unit]. Null when the panel cannot say (older panel or an error): never blocks an action.
  Future<Dependents?> dependents(String unit) async {
    try {
      return Dependents.tryParse(await _send('GET', '/api/mobile/v1/units/dependents?name=${Uri.encodeQueryComponent(unit)}'));
    } on ApiError catch (e) {
      if (e.unauthorised) rethrow;
      return null;
    } catch (_) {
      return null;
    }
  }

  // ---- browsing and restoring backups from the phone (panel 6.31.0, contract section 22)
  /// What is inside one copy ([name] is the copy's file name), optionally only entries containing [q]. A big copy can take a while to read.
  Future<RestoreFiles> backupFiles(String name, {String q = ''}) async {
    final o = RestoreFiles.tryParse(await _send('GET', '$_b/${Uri.encodeComponent(name)}/files${q.isEmpty ? '' : '?q=${Uri.encodeQueryComponent(q)}'}', wait: const Duration(minutes: 5)));
    if (o == null) throw const ApiError(0, 'The panel sent a file list this app does not understand.');
    return o;
  }

  /// Restores chosen [paths] (or the whole copy when empty) into a protected folder on the server. Can take minutes; [key] makes a retry safe.
  Future<RestoreDone> restoreBackup(String name, List<String> paths, String key) async {
    final o = RestoreDone.tryParse(await _send('POST', '$_b/${Uri.encodeComponent(name)}/restore', headers: {'Idempotency-Key': key}, body: {'paths': paths}, wait: const Duration(minutes: 20)));
    if (o == null) throw const ApiError(0, 'The panel sent a restore answer this app does not understand.');
    return o;
  }

  // ---- checking a backup copy from the phone (panel 6.34.0, contract section 23)
  /// Reads one copy right through on the server to see it can still be restored. Nothing is extracted or sent here. A damaged copy is an
  /// answer (ok false), not an error. Can take minutes; [key] makes a retry safe.
  Future<CheckResult> checkBackup(String name, String key) async {
    final o = CheckResult.tryParse(await _send('POST', '$_b/${Uri.encodeComponent(name)}/check', headers: {'Idempotency-Key': key}, wait: const Duration(minutes: 20)));
    if (o == null) throw const ApiError(0, 'The panel sent a check answer this app does not understand.');
    return o;
  }

  /// Deletes one backup copy for good (panel 6.35.0). The name is repeated in the body so a stray call cannot delete by accident.
  /// The panel refuses the last copy, and while a backup or a check runs. [key] makes a retry safe.
  Future<DeleteResult> deleteBackup(String name, String key) async {
    final o = DeleteResult.tryParse(await _send('POST', '$_b/${Uri.encodeComponent(name)}/delete', headers: {'Idempotency-Key': key}, body: {'name': name}, wait: const Duration(minutes: 2)));
    if (o == null) throw const ApiError(0, 'The panel sent a delete answer this app does not understand.');
    return o;
  }

  Future<RestoredFolders> restoredFolders() async {
    final o = RestoredFolders.tryParse(await _send('GET', '$_v1/restores'));
    if (o == null) throw const ApiError(0, 'The panel sent a list of restored folders this app does not understand.');
    return o;
  }

  Future<void> deleteRestored(String folder, String key) =>
      _send('POST', '$_v1/restores/${Uri.encodeComponent(folder)}/delete', headers: {'Idempotency-Key': key}, wait: const Duration(minutes: 3));

  Future<BackupOverview> backups() async {
    final o = BackupOverview.tryParse(await _send('GET', _b));
    if (o == null) throw const ApiError(0, 'The panel sent a backup answer this app does not understand.');
    return o;
  }

  Future<BackupHistory> backupHistory({int limit = 20}) async {
    final h = BackupHistory.tryParse(await _send('GET', '$_b/history?limit=$limit'));
    if (h == null) throw const ApiError(0, 'The panel sent a backup history this app does not understand.');
    return h;
  }

  /// Starts a backup. [key] makes it safe to repeat: the panel never starts a second job for the same key.
  Future<void> startBackup(String key) => _send('POST', '$_b/run', headers: {'Idempotency-Key': key});

  /// Stops the running backup safely. Same key rule as [startBackup].
  Future<void> cancelBackup(String key) => _send('POST', '$_b/cancel', headers: {'Idempotency-Key': key});

  /// [range] is 1h, 6h, 24h or 7d. Returns the decoded answer untouched, so the caller can keep it as the offline copy.
  /// With [start] and [end] (panel clock), a zoomed window instead of the range (panel 7.9.45).
  Future<dynamic> metricsHistory(String range, {int? start, int? end}) =>
      _send('GET', '/api/mobile/v1/metrics/history?${_window(range, start, end)}');

  /// Each container's CPU and memory, the 8 busiest, over the same range or window (panel 7.9.54).
  Future<dynamic> metricsContainers(String range, {int? start, int? end}) =>
      _send('GET', '/api/mobile/v1/metrics/containers?${_window(range, start, end)}');

  /// The response time of every Uptime monitor that has one, over the same range or window (panel 7.9.45).
  Future<dynamic> metricsMonitors(String range, {int? start, int? end}) =>
      _send('GET', '/api/mobile/v1/metrics/monitors?${_window(range, start, end)}');

  static String _window(String range, int? start, int? end) => start != null && end != null
      ? 'start=$start&end=$end'
      : 'range=${Uri.encodeQueryComponent(range)}';

  /// Newest first; with [after] it is oldest first and only newer events (what the background check uses).
  Future<NotificationPage> notifications({String severity = '', String type = '', bool unread = false, int? after, String? cursor, bool forMe = false, int limit = 50}) async {
    final q = <String, String>{'limit': '$limit', if (severity.isNotEmpty) 'severity': severity, if (type.isNotEmpty) 'type': type,
        if (unread) 'unread': 'true', if (after != null) 'after': '$after', if (cursor != null) 'cursor': cursor, if (forMe) 'for_me': 'true'};
    final p = NotificationPage.tryParse(await _send('GET', '$_n?${Uri(queryParameters: q).query}'));
    if (p == null) throw const ApiError(0, 'The panel sent an alert list this app does not understand.');
    return p;
  }

  Future<NotifyCounts> unreadCount() async {
    final c = NotifyCounts.tryParse(await _send('GET', '$_n/unread-count'));
    if (c == null) throw const ApiError(0, 'The panel sent an unread count this app does not understand.');
    return c;
  }

  Future<NotifyCounts> markRead({List<String> ids = const [], String? upTo, bool all = false}) async {
    final c = NotifyCounts.tryParse(await _send('POST', '$_n/read', body: {'ids': ids, if (upTo != null) 'up_to': upTo, 'all': all}));
    if (c == null) throw const ApiError(0, 'The panel sent an answer this app does not understand.');
    return c;
  }

  Future<DeviceReg> _dev(Future<dynamic> f) async {
    final d = DeviceReg.tryParse(await f);
    if (d == null) throw const ApiError(0, 'The panel sent an answer this app does not understand.');
    return d;
  }

  /// [endpoint] is the UnifiedPush address from the ntfy app (provider 'unifiedpush', panel 6.48.0); 'poll' has none.
  Future<DeviceReg> registerDevice(String appVersion, {String provider = 'poll', String? endpoint}) =>
      _dev(_send('POST', '$_n/devices', body: {'provider': provider, 'platform': 'android', 'app_version': appVersion, if (endpoint != null) 'endpoint': endpoint}));
  Future<DeviceReg> myDevice() => _dev(_send('GET', '$_n/devices/me'));
  Future<DeviceReg> unregisterDevice() => _dev(_send('DELETE', '$_n/devices/me'));
  Future<DeviceReg> setPrefs(String minSeverity) => _dev(_send('PUT', '$_n/preferences', body: {'min_severity': minSeverity}));

  /// Tells the panel to forget this phone.
  Future<void> unpair() => _send('POST', '/api/mobile/unpair');

  /// Service actions use the same endpoint the browser uses; the panel decides what a phone may do.
  Future<String> serviceAction(String unit, String action) async {
    final d = await _send('POST', '/api/units/action', body: {'name': unit, 'action': action});
    return d is Map ? '${d['message'] ?? ''}' : '';
  }

  Future<List<UnitInfo>> units() async {
    final d = await _send('GET', '/api/units');
    if (d is! List) return const [];
    return [for (final u in d) if (u is Map) UnitInfo.fromJson(Map<String, dynamic>.from(u))];
  }

  /// Each service's own memory, by name (panel 7.9.88; services of 32 MB and up). Empty when the panel cannot say.
  Future<Map<String, ServiceMemory>> serviceMemory() async => ServiceMemory.listFrom(await _send('GET', '/api/units/memory'));

  /// One service's memory over the last 24 hours (panel 7.9.88).
  Future<ServiceMemoryHistory?> serviceMemoryHistory(String name) async =>
      ServiceMemoryHistory.tryParse(await _send('GET', '/api/units/memory/history?name=${Uri.encodeQueryComponent(name)}'));

  Future<String> unitLogs(String name, {int lines = 100}) async {
    final d = await _send('GET', '/api/units/logs?name=${Uri.encodeQueryComponent(name)}&lines=$lines');
    return d is Map ? '${d['text'] ?? ''}' : '';
  }

  Future<UpdatesOverview> updates() async =>
      UpdatesOverview.fromJson(Map<String, dynamic>.from(await _send('GET', '/api/updates') as Map));

  /// [kind] is "update" (refresh the lists) or "upgrade" (install). Returns the job id.
  Future<String> startUpdates(String kind) async {
    assert(kind == 'update' || kind == 'upgrade');
    final d = await _send('POST', '/api/updates/run/$kind');
    return d is Map ? '${d['id'] ?? ''}' : '';
  }

  Future<JobState> job({String id = '', int since = 0}) async => JobState.fromJson(Map<String, dynamic>.from(
      await _send('GET', '/api/updates/job?since=$since&id=${Uri.encodeQueryComponent(id)}') as Map));

  Future<RebootInfo> rebootInfo() async =>
      RebootInfo.fromJson(Map<String, dynamic>.from(await _send('GET', '/api/reboot') as Map));

  Future<ScheduleInfo> schedule() async =>
      ScheduleInfo.fromJson(Map<String, dynamic>.from(await _send('GET', '/api/schedule') as Map));

  /// [at] is seconds since 1970. The server needs it between 2 minutes and 30 days away.
  Future<ScheduleInfo> setRestart(int at) async =>
      ScheduleInfo.fromJson(Map<String, dynamic>.from(await _send('POST', '/api/schedule/set', body: {'at': at}) as Map));

  Future<ScheduleInfo> cancelRestart() async =>
      ScheduleInfo.fromJson(Map<String, dynamic>.from(await _send('POST', '/api/schedule/cancel') as Map));

  void close() => _http.close(force: true);
}
