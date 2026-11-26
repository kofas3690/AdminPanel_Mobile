import 'models.dart';

/// Your Terminal snippets, to look at and copy (panel 6.54.0, contract section 28; app 0.41.0).
/// Made and changed on the web panel's Terminal page; the phone has no Terminal, so nothing runs from here.
/// A tolerant parser: an odd entry is left out, never invented. Commands are plain text, never links.
const snippetsMax = 30;

class Snippet {
  final String id, name, cmd;
  const Snippet(this.id, this.name, this.cmd);

  static final _ctl = RegExp(r'[\x00-\x1f\x7f]');

  static Snippet? tryParse(Object? j) {
    if (j is! Map) return null;
    final id = j['id'], name = j['name'], cmd = j['cmd'];
    if (id is! String || name is! String || cmd is! String) return null;
    if (id.isEmpty || id.length > 40 || name.isEmpty || name.length > 40 || cmd.isEmpty || cmd.length > 1000) return null;
    if (_ctl.hasMatch(name) || _ctl.hasMatch(cmd)) return null;
    return Snippet(id, name, cmd);
  }
}

List<Snippet>? parseSnippets(Object? json) {
  final d = envelopeData(json);
  if (d == null || d['snippets'] is! List) return null;
  final out = <Snippet>[];
  for (final e in d['snippets'] as List) {
    final s = Snippet.tryParse(e);
    if (s != null) out.add(s);
    if (out.length >= snippetsMax) break;
  }
  return out;
}
