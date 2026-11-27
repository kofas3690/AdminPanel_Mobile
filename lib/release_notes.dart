import 'models.dart';

/// Release notes (panel 6.60.0, contract section 31; app 0.44.0). Plain text: shown as text, never as HTML.
/// A tolerant parser: an odd entry is left out, never invented.
String _s(Object? v, int n) => v is String ? (v.length > n ? v.substring(0, n) : v) : '';

class ReleaseNote {
  final String version, published, url, notes, source;
  const ReleaseNote({required this.version, this.published = '', this.url = '', this.notes = '', this.source = 'github'});

  static final _ver = RegExp(r'^\d{1,4}\.\d{1,4}\.\d{1,4}$');
  static final _date = RegExp(r'^\d{4}-\d\d-\d\d$');

  static ReleaseNote? tryParse(Object? j) {
    if (j is! Map) return null;
    final v = j['version'];
    if (v is! String || !_ver.hasMatch(v)) return null;
    final url = _s(j['url'], 200);
    final pub = _s(j['published'], 10);
    return ReleaseNote(
      version: v,
      published: _date.hasMatch(pub) ? pub : '',
      // only this project's release pages are opened
      url: url.startsWith('https://github.com/kofas3690/AdminPanel/releases') ? url : '',
      notes: _s(j['notes'], 4200),
      source: j['source'] == 'apt' ? 'apt' : 'github',
    );
  }

  /// "2026-11-28", or for an apt-only version, where its notes are.
  String get sub => published.isNotEmpty ? published : (source == 'apt' ? 'in apt; notes on the release page' : '');

  String get body => notes.trim().isNotEmpty
      ? notes.trim()
      : source == 'apt'
          ? 'apt offers this version. Its notes are on the release page.'
          : 'No notes for this version.';
}

class ReleaseNotes {
  final String current, githubError;
  final bool githubOff;
  final List<ReleaseNote> newer;
  final String thisTitle, thisDate, thisNotes;
  const ReleaseNotes({this.current = '', this.githubError = '', this.githubOff = false, this.newer = const [],
      this.thisTitle = '', this.thisDate = '', this.thisNotes = ''});

  static ReleaseNotes? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['newer'] is! List) return null;
    final t = d['this'] is Map ? d['this'] as Map : const {};
    return ReleaseNotes(
      current: _s(d['current'], 20),
      githubError: _s(d['github_error'], 200),
      githubOff: d['github_off'] == true,
      newer: [for (final x in d['newer'] as List) ReleaseNote.tryParse(x)].whereType<ReleaseNote>().take(5).toList(),
      thisTitle: _s(t['title'], 200),
      thisDate: _s(t['date'], 10),
      thisNotes: _s(t['notes'], 4200),
    );
  }

  String get heading => newer.length == 1
      ? 'What is new since $current'
      : 'What is new since $current (${newer.length} versions)';
}
