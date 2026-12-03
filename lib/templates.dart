import 'dart:math';
import 'models.dart';

/// App templates (panel 6.90.0, contract section 37; app 0.52.0): the web panel's "From a template" on the phone, for
/// administrators on a full phone (capability templates). Tolerant parsers: an odd value is left out, never invented.
final _idRe = RegExp(r'^[a-z0-9][a-z0-9_.-]{0,79}$');
final _iconRe = RegExp(r'^[a-z0-9][a-z0-9-]{0,79}$');
final _envRe = RegExp(r'^[A-Za-z_][A-Za-z0-9_.]{0,127}$');
final _jobRe = RegExp(r'^[0-9a-f]{8,32}$');
final containerNameRe = RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9_.-]{0,62}$');
final stackNameRe = RegExp(r'^[a-z0-9][a-z0-9_-]{0,63}$');
const listenChoices = ['', '127.0.0.1', 'vpn']; // all addresses, this server only, VPN only
const templateJobStates = ['running', 'done', 'failed'];

String _s(Object? v, int n) => v is String ? (v.length > n ? v.substring(0, n) : v) : '';
int? _int(Object? v) => v is int ? v : null;
List<String> _strs(Object? v, int n, int max) => v is List ? [for (final x in v.take(max)) if (x is String) _s(x, n)] : const [];

/// A new random password for an app, made on the phone: 24 letters and digits.
String newAppPassword([Random? rng]) {
  final r = rng ?? Random.secure();
  const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789';
  return List.generate(24, (_) => chars[r.nextInt(chars.length)]).join();
}

/// What "who can reach it" means, in words.
String listenWords(String ip) => switch (ip) { '127.0.0.1' => 'This server only', 'vpn' => 'VPN only', _ => 'All addresses' };

class TemplateRow {
  final String id, title, category, about, source, kind;
  final String? icon;
  final List<String> needs, inUse;
  final bool stackOk;
  const TemplateRow({required this.id, this.title = '', this.category = '', this.about = '', this.source = 'panel', this.kind = 'container', this.icon,
      this.needs = const [], this.inUse = const [], this.stackOk = false});

  static TemplateRow? tryParse(Object? j) {
    if (j is! Map) return null;
    final id = _s(j['id'], 80);
    if (!_idRe.hasMatch(id)) return null;
    final ic = _s(j['icon'], 80);
    return TemplateRow(id: id, title: _s(j['title'], 100), category: _s(j['category'], 60), about: _s(j['about'], 400),
        source: _s(j['source'], 20) == 'linuxserver.io' ? 'linuxserver.io' : 'panel', kind: _s(j['kind'], 20) == 'stack' ? 'stack' : 'container',
        icon: _iconRe.hasMatch(ic) ? ic : null, needs: _strs(j['needs'], 120, 20), inUse: _strs(j['in_use'], 100, 5), stackOk: j['stack_ok'] == true);
  }

  bool get isStack => kind == 'stack';
  /// It can start as a container from the phone.
  bool get canRun => !isStack && needs.isEmpty;
  bool get canStack => stackOk;
}

class TemplateList {
  final bool vpn;
  final String vpnAddress, lsioUpdated, lsioSource;
  final int lsioCount;
  final List<TemplateRow> templates;
  const TemplateList({this.vpn = false, this.vpnAddress = '', this.lsioUpdated = '', this.lsioSource = '', this.lsioCount = 0, this.templates = const []});

  static TemplateList? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['templates'] is! List) return null;
    final l = d['lsio'] is Map ? d['lsio'] as Map : const {};
    return TemplateList(vpn: d['vpn'] == true, vpnAddress: _s(d['vpn_address'], 60), lsioCount: _int(l['count']) ?? 0,
        lsioUpdated: _s(l['updated'], 40), lsioSource: _s(l['source'], 20),
        templates: [for (final x in (d['templates'] as List).take(1000)) if (TemplateRow.tryParse(x) case final r?) r]);
  }

  /// The panel's own kinds first, in their order, then LinuxServer.io's, A to Z (as the web page shows them).
  List<String> get categories {
    final own = <String>[], more = <String>[];
    for (final t in templates) {
      if (own.contains(t.category) || more.contains(t.category)) continue;
      (t.source == 'panel' ? own : more).add(t.category);
    }
    more.sort();
    return [...own, ...more];
  }

  /// Search by title, what it is, kind or image name; one kind, or all.
  List<TemplateRow> filter(String q, {String category = ''}) {
    final t = q.trim().toLowerCase();
    return templates.where((r) => (category.isEmpty || r.category == category) &&
        (t.isEmpty || '${r.title} ${r.about} ${r.category}'.toLowerCase().contains(t))).toList();
  }
}

class TemplatePort {
  final int host, container;
  final String proto, ip, web, about;
  final bool moved;
  const TemplatePort(this.host, this.container, this.proto, this.ip, this.web, this.about, this.moved);
}

class TemplateVolume {
  final String source, target, about;
  final bool readOnly;
  const TemplateVolume(this.source, this.target, this.about, this.readOnly);
  /// Its folder on the server for a container called [name].
  String sourceFor(String name) => source.replaceAll('{name}', name);
}

class TemplateEnv {
  final String name, value;
  final bool secret;
  const TemplateEnv(this.name, this.value, this.secret);
}

class TemplateDetail {
  final TemplateRow row;
  final String image, docs, note, name, vpnAddress;
  final int? shmMb;
  final bool vpn;
  final List<TemplatePort> ports;
  final List<TemplateVolume> volumes;
  final List<TemplateEnv> env;
  final List<String> extras;
  const TemplateDetail({required this.row, this.image = '', this.docs = '', this.note = '', this.name = '', this.vpnAddress = '', this.shmMb, this.vpn = false,
      this.ports = const [], this.volumes = const [], this.env = const [], this.extras = const []});

  static TemplateDetail? tryParse(Object? json) {
    final d = envelopeData(json);
    final row = TemplateRow.tryParse(d);
    if (d == null || row == null || d['ports'] is! List) return null;
    List<Map> maps(Object? v, int max) => v is List ? [for (final x in v.take(max)) if (x is Map) x] : const [];
    final ports = <TemplatePort>[];
    for (final p in maps(d['ports'], 20)) {
      final h = _int(p['host']), c = _int(p['container']), ip = _s(p['ip'], 20), pr = _s(p['proto'], 4);
      if (h == null || c == null || h < 1 || h > 65535 || c < 1 || c > 65535) return null; // the ports must all be there, in order
      ports.add(TemplatePort(h, c, pr == 'udp' ? 'udp' : 'tcp', listenChoices.contains(ip) ? ip : '', ['http', 'https'].contains(_s(p['web'], 8)) ? _s(p['web'], 8) : '',
          _s(p['about'], 200), p['moved'] == true));
    }
    final docs = _s(d['docs'], 300);
    final shm = _int(d['shm_mb']);
    return TemplateDetail(
      row: row, image: _s(d['image'], 300), docs: docs.startsWith('https://') ? docs : '', note: _s(d['note'], 600), name: _s(d['name'], 64),
      vpnAddress: _s(d['vpn_address'], 60), vpn: d['vpn'] == true, shmMb: shm != null && shm > 0 ? shm : null, ports: ports,
      volumes: [for (final v in maps(d['volumes'], 20)) if (_s(v['target'], 300).startsWith('/'))
        TemplateVolume(_s(v['source'], 300), _s(v['target'], 300), _s(v['about'], 200), v['read_only'] == true)],
      env: [for (final e in maps(d['env'], 100)) if (_envRe.hasMatch(_s(e['name'], 128))) TemplateEnv(_s(e['name'], 128), _s(e['value'], 4000), e['secret'] == true)],
      extras: _strs(d['extras'], 300, 20),
    );
  }
}

/// The answer to Start or Make it a stack: the job to follow.
class TemplateStarted {
  final String job, name;
  final List<int> vpnPorts;
  const TemplateStarted(this.job, this.name, this.vpnPorts);
  static TemplateStarted? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null) return null;
    final j = _s(d['job'], 32);
    if (!_jobRe.hasMatch(j)) return null;
    return TemplateStarted(j, _s(d['name'], 64), [for (final p in (d['vpn_ports'] is List ? d['vpn_ports'] as List : const []).take(20)) if (p is int) p]);
  }
}

class TemplateJob {
  final String id, title, status, error;
  final String? container;
  final List<String> lines;
  const TemplateJob({required this.id, this.title = '', this.status = '', this.error = '', this.container, this.lines = const []});
  static TemplateJob? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null) return null;
    final id = _s(d['id'], 32), st = _s(d['status'], 10), c = _s(d['container'], 64);
    if (!_jobRe.hasMatch(id) || !templateJobStates.contains(st)) return null;
    return TemplateJob(id: id, title: _s(d['title'], 200), status: st, error: _s(d['error'], 300),
        container: RegExp(r'^[0-9a-f]{64}$').hasMatch(c) ? c : null, lines: _strs(d['lines'], 400, 60));
  }
  bool get running => status == 'running';
  bool get ok => status == 'done';
}
