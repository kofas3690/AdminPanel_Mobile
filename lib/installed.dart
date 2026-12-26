import 'containers.dart' show OpenLink;
import 'models.dart';

/// The app store's Installed tab (panel 7.9.108, contract section 58; app 0.76.24): every container, matched to the store by
/// its image: a panel or LinuxServer.io template's title and what it is, a Docker Hub image's name, or the image as it is.
/// With its state, Open links, an update of its tag, and newer versions the panel already knows. Tolerant parsers: an odd
/// value is left out, never invented.
final _idRe = RegExp(r'^[0-9a-f]{64}$');

String _s(Object? v, int n) => v is String ? (v.length > n ? v.substring(0, n) : v) : '';

class InstalledApp {
  final String id, name, image, state, status, health, stack, icon, title, about, category, template, source, update;
  final String newest; // the version a badge names (the fix, else the minor, else the major), or empty
  final List<OpenLink> open;
  const InstalledApp({required this.id, this.name = '', this.image = '', this.state = '', this.status = '', this.health = '', this.stack = '',
      this.icon = '', this.title = '', this.about = '', this.category = '', this.template = '', this.source = 'other', this.update = '',
      this.newest = '', this.open = const []});

  static InstalledApp? tryParse(Object? j) {
    if (j is! Map) return null;
    final id = _s(j['id'], 64);
    if (!_idRe.hasMatch(id)) return null;
    var newest = '';
    final n = j['newer'];
    if (n is Map) {
      for (final k in const ['fix', 'minor', 'major']) {
        final v = n[k];
        if (v is Map && _s(v['tag'], 128).isNotEmpty) { newest = _s(v['tag'], 128); break; }
      }
    }
    final src = _s(j['source'], 10);
    final name = _s(j['name'], 100), image = _s(j['image'], 300), title = _s(j['title'], 120);
    return InstalledApp(id: id, name: name, image: image, state: _s(j['state'], 20), status: _s(j['status'], 120), health: _s(j['health'], 20),
        stack: _s(j['stack'], 100), icon: _s(j['icon'], 60), title: title.isEmpty ? (name.isEmpty ? image : name) : title,
        about: _s(j['about'], 400), category: _s(j['category'], 60), template: _s(j['template'], 120),
        source: const ['panel', 'lsio', 'hub', 'other'].contains(src) ? src : 'other', update: _s(j['update'], 20), newest: newest,
        open: OpenLink.parse(j['open']));
  }

  bool get running => state == 'running';
  bool get unhealthy => health == 'unhealthy';
  bool get hasUpdate => newest.isNotEmpty || update == 'update';

  /// Where it came from, in words.
  String get from => switch (source) { 'panel' => 'Panel template', 'lsio' => 'LinuxServer.io', 'hub' => 'Docker Hub', _ => 'Image' };

  String get stateWords => !running ? 'Stopped' : unhealthy ? 'Unhealthy' : 'Running';
}

class InstalledApps {
  final bool running; // Docker is running
  final String error;
  final List<InstalledApp> apps;
  const InstalledApps({this.running = true, this.error = '', this.apps = const []});

  static InstalledApps? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['apps'] is! List) return null;
    return InstalledApps(running: d['running'] != false, error: _s(d['error'], 300),
        apps: [for (final x in (d['apps'] as List).take(500)) if (InstalledApp.tryParse(x) case final a?) a]);
  }

  int get runningCount => apps.where((a) => a.running).length;
  int get updates => apps.where((a) => a.hasUpdate).length;

  /// [q] searches its title, name, image and stack; [show] is '', 'running', 'stopped' or 'updates'.
  List<InstalledApp> filter(String q, {String show = ''}) {
    final w = q.trim().toLowerCase();
    return [
      for (final a in apps)
        if ((w.isEmpty || '${a.title} ${a.name} ${a.image} ${a.stack}'.toLowerCase().contains(w)) &&
            (show == '' || (show == 'running' ? a.running : show == 'stopped' ? !a.running : a.hasUpdate)))
          a
    ];
  }

  /// Apps first, then each stack's containers: the group names in order.
  List<String> get groups => [if (apps.any((a) => a.stack.isEmpty)) '', ...{for (final a in apps) if (a.stack.isNotEmpty) a.stack}];
}
