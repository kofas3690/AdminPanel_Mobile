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
