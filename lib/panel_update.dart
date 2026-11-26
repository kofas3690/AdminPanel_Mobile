import 'models.dart';

/// Is a newer AdminPanel out? (panel 6.51.0, contract section 27; app 0.39.0)
/// The panel only tells; the phone only shows it. A tolerant parser: anything odd is left out, never invented.
final panelVersionRe = RegExp(r'^\d{1,4}\.\d{1,4}\.\d{1,4}$');
const panelReleasesUrl = 'https://github.com/kofas3690/AdminPanel/releases';

class PanelUpdate {
  final String current, latest, source, url, how;
  final bool newer;
  final int? checked;
  const PanelUpdate({this.current = '', this.latest = '', this.newer = false, this.source = '', this.url = '', this.how = '', this.checked});

  static PanelUpdate? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null) return null;
    String s(String k) => d[k] is String ? d[k] as String : '';
    final cur = panelVersionRe.hasMatch(s('current')) ? s('current') : '';
    final lat = panelVersionRe.hasMatch(s('latest')) ? s('latest') : '';
    final url = s('url');
    final how = s('how');
    return PanelUpdate(
      current: cur,
      latest: lat,
      newer: d['newer'] == true && lat.isNotEmpty,
      source: const ['apt', 'github'].contains(s('source')) ? s('source') : '',
      // only this project's release pages are opened from the phone
      url: (url == panelReleasesUrl || url.startsWith('$panelReleasesUrl/')) && url.length < 200 && !url.contains('..') ? url : '',
      how: how.length <= 600 ? how : '',
      checked: d['checked'] is int ? d['checked'] as int : null,
    );
  }

  /// One line for the card.
  String get headline => newer ? 'AdminPanel $latest is available' : 'AdminPanel ${current.isEmpty ? '' : '$current '}is up to date';

  String get detail {
    if (!newer) return '';
    final has = current.isEmpty ? '' : 'This server has $current. ';
    return source == 'apt'
        ? '${has}It comes from the AdminPanel APT repository, so Install updates above includes it.'
        : '${has}Run the command below on the server (in the web panel\'s Terminal or over SSH).';
  }
}

/// Versions compare as numbers (6.10.0 is newer than 6.9.9). -1, 0 or 1; an invalid version counts as the oldest.
int comparePanelVersions(String a, String b) {
  List<int>? k(String v) => panelVersionRe.hasMatch(v) ? [for (final p in v.split('.')) int.parse(p)] : null;
  final x = k(a), y = k(b);
  if (x == null || y == null) return x == null ? (y == null ? 0 : -1) : 1;
  for (var i = 0; i < 3; i++) {
    if (x[i] != y[i]) return x[i] < y[i] ? -1 : 1;
  }
  return 0;
}

/// Across the paired servers (app 0.40.0): the newest AdminPanel any of them runs or knows is out.
String newestPanel(Iterable<PanelUpdate?> all) {
  var best = '';
  for (final u in all) {
    if (u == null) continue;
    for (final v in [u.current, u.latest]) {
      if (panelVersionRe.hasMatch(v) && (best.isEmpty || comparePanelVersions(v, best) > 0)) best = v;
    }
  }
  return best;
}

/// Whether this server runs an older AdminPanel than [newest]. Unknown versions are never called behind.
bool panelBehind(PanelUpdate? u, String newest) =>
    u != null && panelVersionRe.hasMatch(u.current) && newest.isNotEmpty && comparePanelVersions(u.current, newest) < 0;
