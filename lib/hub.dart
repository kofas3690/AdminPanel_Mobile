import 'models.dart';

/// The app store's Docker Hub (panel 7.9.105, contract section 56; app 0.76.21). Tolerant parsers: an odd value is left
/// out, never invented. Only docker.io/NAME:TAG names are ever sent back to the panel.
const _part = r'[a-z0-9]+(?:(?:[._]|__|-+)[a-z0-9]+)*';
final hubRepoRe = RegExp('^(?:$_part/)?$_part\$');
final hubTagRe = RegExp(r'^[A-Za-z0-9_][A-Za-z0-9_.-]{0,127}$');
final hubImageRe = RegExp('^docker\\.io/(?:library/)?(?:$_part/)?$_part:[A-Za-z0-9_][A-Za-z0-9_.-]{0,127}\$');
final _iconRe = RegExp(r'^[a-z0-9][a-z0-9-]{0,79}$');
final hubTargetRe = RegExp(r'^/[A-Za-z0-9_.@+/-]{0,250}$');
final hubEnvRe = RegExp(r'^[A-Za-z_][A-Za-z0-9_]{0,99}$');

String _s(Object? v, int n) => v is String ? (v.length > n ? v.substring(0, n) : v) : '';
int _n(Object? v) => v is int && v >= 0 ? v : 0;

/// 12000000000 -> 12B, 3200 -> 3.2K.
String hubCount(int n) {
  String f(double x, String u) => '${x >= 100 || x == x.roundToDouble() ? x.round() : x.toStringAsFixed(1)}$u';
  if (n >= 1000000000) return f(n / 1e9, 'B');
  if (n >= 1000000) return f(n / 1e6, 'M');
  if (n >= 1000) return f(n / 1e3, 'K');
  return '$n';
}

/// 72000000 -> 72 MB.
String hubSize(int b) => b <= 0 ? '' : b >= 1e9 ? '${(b / 1e9).toStringAsFixed(2)} GB' : '${(b / 1e6).round().clamp(1, 999)} MB';

/// How long ago, in short: 5m, 3h, 8d, 2y.
String hubAgo(String iso, [DateTime? now]) {
  final t = DateTime.tryParse(iso);
  if (t == null) return '';
  final s = (now ?? DateTime.now()).toUtc().difference(t.toUtc()).inSeconds.clamp(0, 1 << 40);
  if (s < 3600) return '${(s / 60).round().clamp(1, 59)}m';
  if (s < 86400) return '${(s / 3600).round()}h';
  if (s < 86400 * 365) return '${(s / 86400).round()}d';
  return '${(s / 86400 / 365).round()}y';
}

class HubItem {
  final String name, image, publisher, description, updated, page;
  final String? icon;
  final bool official;
  final int stars, pulls;
  final List<String> categories;
  const HubItem({required this.name, required this.image, this.publisher = '', this.description = '', this.updated = '', this.page = '', this.icon,
      this.official = false, this.stars = 0, this.pulls = 0, this.categories = const []});

  static HubItem? tryParse(Object? j) {
    if (j is! Map) return null;
    final name = _s(j['name'], 200);
    if (!hubRepoRe.hasMatch(name)) return null;
    final official = j['official'] == true && !name.contains('/');
    final ic = _s(j['icon'], 80), page = _s(j['page'], 300);
    return HubItem(name: name, image: 'docker.io/${name.contains('/') ? name : 'library/$name'}', official: official,
        publisher: official ? 'Docker' : name.contains('/') ? name.split('/').first : _s(j['publisher'], 100),
        description: _s(j['description'], 300), updated: _s(j['updated'], 40), page: page.startsWith('https://hub.docker.com/') ? page : '',
        icon: _iconRe.hasMatch(ic) ? ic : null, stars: _n(j['stars']), pulls: _n(j['pulls']),
        categories: [for (final c in (j['categories'] is List ? j['categories'] as List : const []).take(6)) if (c is String && c.isNotEmpty) _s(c, 40)]);
  }

  /// Who made it, in words.
  String get by => official ? 'Docker Official Image' : 'by $publisher';
}

List<HubItem> _items(Object? v) => v is List ? [for (final x in v.take(2000)) if (HubItem.tryParse(x) case final i?) i] : const [];
List<(String, int)> _counts(Object? v) => v is List
    ? [for (final x in v.take(200)) if (x is List && x.length == 2 && x[0] is String && x[1] is int) (_s(x[0], 60), x[1] as int)]
    : const [];

/// Before a search: the most pulled images of Docker and well-known publishers.
class HubBrowse {
  final List<HubItem> results;
  final List<(String, int)> categories, publishers;
  final int missing;
  const HubBrowse({this.results = const [], this.categories = const [], this.publishers = const [], this.missing = 0});
  static HubBrowse? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['results'] is! List) return null;
    return HubBrowse(results: _items(d['results']), categories: _counts(d['categories']), publishers: _counts(d['publishers']), missing: _n(d['missing']));
  }

  /// One section: all, only Docker's own (official true), or only the others (false); one category or publisher.
  List<HubItem> pick({bool? official, String category = '', String publisher = ''}) => results.where((x) =>
      (official == null || x.official == official) && (category.isEmpty || x.categories.contains(category)) &&
      (publisher.isEmpty || (publisher == 'Docker' ? x.official : x.publisher == publisher))).toList();
}

class HubSearch {
  final List<HubItem> results;
  final int count, page;
  final bool more;
  const HubSearch({this.results = const [], this.count = 0, this.page = 1, this.more = false});
  static HubSearch? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['results'] is! List) return null;
    return HubSearch(results: _items(d['results']), count: _n(d['count']), page: _n(d['page']) < 1 ? 1 : _n(d['page']), more: d['more'] == true);
  }
}

class HubTag {
  final String name, image, updated;
  final int size;
  final List<String> archs;
  final bool here;
  const HubTag({required this.name, required this.image, this.updated = '', this.size = 0, this.archs = const [], this.here = true});
}

class HubTags {
  final String repo, arch;
  final List<HubTag> tags;
  final int page;
  final bool more;
  const HubTags({required this.repo, this.arch = '', this.tags = const [], this.page = 1, this.more = false});
  static HubTags? tryParse(Object? json) {
    final d = envelopeData(json);
    final repo = _s(d?['repo'], 200);
    if (d == null || !hubRepoRe.hasMatch(repo) || d['tags'] is! List) return null;
    final tags = <HubTag>[];
    for (final t in (d['tags'] as List).take(500)) {
      if (t is! Map) continue;
      final n = _s(t['name'], 128), img = _s(t['image'], 300);
      if (!hubTagRe.hasMatch(n) || !hubImageRe.hasMatch(img) || !img.endsWith(':$n')) continue;
      tags.add(HubTag(name: n, image: img, updated: _s(t['updated'], 40), size: _n(t['size']), here: t['here'] != false,
          archs: [for (final a in (t['archs'] is List ? t['archs'] as List : const []).take(20)) if (a is String && a.isNotEmpty) _s(a, 30)]));
    }
    return HubTags(repo: repo, arch: _s(d['arch'], 20), tags: tags, page: _n(d['page']) < 1 ? 1 : _n(d['page']), more: d['more'] == true);
  }

  /// The version Get offers first: latest when this server can run it, else the newest it can.
  HubTag? get best {
    for (final t in tags) { if (t.name == 'latest' && t.here) return t; }
    for (final t in tags) { if (t.here) return t; }
    return null;
  }
}

class HubPort {
  final int container;
  final String proto;
  const HubPort(this.container, this.proto);
}

class HubVolume {
  final String target, folder;
  const HubVolume(this.target, this.folder);
}

/// What the downloaded image declares, for the start form.
class HubImageInfo {
  final String image, name, base, vpnAddress;
  final bool downloaded, vpn;
  final List<HubPort> ports;
  final List<HubVolume> volumes;
  const HubImageInfo({required this.image, this.name = '', this.base = '/srv/apps', this.vpnAddress = '', this.downloaded = false, this.vpn = false,
      this.ports = const [], this.volumes = const []});
  static HubImageInfo? tryParse(Object? json) {
    final d = envelopeData(json);
    final img = _s(d?['image'], 300);
    if (d == null || !hubImageRe.hasMatch(img)) return null;
    List<Map> maps(Object? v) => v is List ? [for (final x in v.take(20)) if (x is Map) x] : const [];
    return HubImageInfo(image: img, name: _s(d['name'], 63), base: _s(d['base'], 100).startsWith('/') ? _s(d['base'], 100) : '/srv/apps',
        vpnAddress: _s(d['vpn_address'], 60), downloaded: d['downloaded'] == true, vpn: d['vpn'] == true,
        ports: [for (final p in maps(d['ports'])) if (p['container'] is int && (p['container'] as int) >= 1 && (p['container'] as int) <= 65535)
          HubPort(p['container'] as int, _s(p['proto'], 4) == 'udp' ? 'udp' : 'tcp')],
        volumes: [for (final v in maps(d['volumes'])) if (hubTargetRe.hasMatch(_s(v['target'], 251)) && _s(v['target'], 251) != '/')
          HubVolume(_s(v['target'], 251), _s(v['folder'], 60).isEmpty ? 'data' : _s(v['folder'], 60))]);
  }
}
