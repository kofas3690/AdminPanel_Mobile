import 'models.dart';

/// Editing command presets from the phone (panel 6.24.0, contract section 20). Only administrators on a full phone, and only
/// when an administrator switched it on in the web panel. The panel re-checks every entry, so these helpers only make typing
/// comfortable and keep obviously wrong input from being sent.
int? _i(Object? v) => v is num && v.isFinite ? v.toInt() : null;
String _s(Object? v) => v is String ? v : '';

const maxManaged = 20; // what the panel allows
final RegExp presetIdPattern = RegExp(r'^[a-z0-9][a-z0-9_-]{0,39}$');

class ManagedPreset {
  final String id, label, description, kind, note;
  final List<String> argv;
  final int timeout;
  final bool adminOnly;
  const ManagedPreset({
    required this.id, required this.label, required this.argv, this.description = '', this.kind = 'changes',
    this.note = '', this.timeout = 20, this.adminOnly = false,
  });

  ManagedPreset copyWith({String? label, List<String>? argv, String? description, String? kind, String? note, int? timeout, bool? adminOnly}) => ManagedPreset(
        id: id, label: label ?? this.label, argv: argv ?? this.argv, description: description ?? this.description, kind: kind ?? this.kind,
        note: note ?? this.note, timeout: timeout ?? this.timeout, adminOnly: adminOnly ?? this.adminOnly);

  Map<String, dynamic> toJson() => {
        'id': id, 'label': label, 'description': description, 'kind': kind, 'argv': argv, 'timeout': timeout, 'note': note, 'admin_only': adminOnly,
      };

  static ManagedPreset? tryParse(Object? j) {
    if (j is! Map || j['id'] is! String || (j['id'] as String).isEmpty || j['argv'] is! List) return null;
    final argv = <String>[for (final a in j['argv'] as List) if (a is String) a];
    if (argv.isEmpty) return null;
    final label = _s(j['label']).trim();
    return ManagedPreset(
      id: j['id'] as String, label: label.isEmpty ? j['id'] as String : label, argv: argv, description: _s(j['description']),
      kind: _s(j['kind']) == 'safe' ? 'safe' : 'changes', note: _s(j['note']), timeout: (_i(j['timeout']) ?? 20).clamp(1, 25).toInt(), adminOnly: j['admin_only'] == true,
    );
  }
}

class ManagedPresets {
  final List<ManagedPreset> presets;
  final int skipped, max;
  const ManagedPresets({this.presets = const [], this.skipped = 0, this.max = maxManaged});

  static ManagedPresets? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['presets'] is! List) return null;
    final out = <ManagedPreset>[];
    for (final e in d['presets'] as List) {
      final p = ManagedPreset.tryParse(e);
      if (p != null) out.add(p);
      if (out.length >= 40) break;
    }
    return ManagedPresets(presets: out, skipped: _i(d['skipped']) ?? 0, max: (_i(d['max']) ?? maxManaged).clamp(1, 40).toInt());
  }
}

class CommandSplit {
  final List<String> parts;
  final String? error;
  const CommandSplit(this.parts, [this.error]);
}

/// A command line to its parts, the way the web editor does it: spaces separate, 'single' and "double" quotes group, a backslash
/// escapes the next character. Nothing is expanded; the panel runs the parts exactly as written, with no shell.
CommandSplit splitCommandLine(String line) {
  final out = <String>[];
  final cur = StringBuffer();
  var has = false;
  String? q;
  for (var i = 0; i < line.length; i++) {
    final ch = line[i];
    if (q != null) {
      if (ch == q) {
        q = null;
      } else if (ch == r'\' && q == '"' && i + 1 < line.length) {
        cur.write(line[++i]);
      } else {
        cur.write(ch);
      }
    } else if (ch == "'" || ch == '"') {
      q = ch;
      has = true;
    } else if (ch == r'\' && i + 1 < line.length) {
      cur.write(line[++i]);
      has = true;
    } else if (RegExp(r'\s').hasMatch(ch)) {
      if (cur.isNotEmpty || has) {
        out.add(cur.toString());
        cur.clear();
        has = false;
      }
    } else {
      cur.write(ch);
      has = true;
    }
  }
  if (q != null) return const CommandSplit([], 'a quote is not closed');
  if (cur.isNotEmpty || has) out.add(cur.toString());
  return CommandSplit(out);
}

final RegExp _plain = RegExp(r'^[A-Za-z0-9_/.,:=@%+-]+$');

String _quote(String a) {
  if (_plain.hasMatch(a)) return a;
  final esc = a.replaceAllMapped(RegExp(r'(["\\])'), (m) => '\\${m[1]}');
  return '"$esc"';
}

/// The parts back to one line to show and edit (quotes only where needed).
String joinCommandLine(List<String> argv) => argv.map(_quote).join(' ');

/// A short lower-case id from the name: letters and digits, dashes between, at most 40 characters.
String slugId(String label) {
  final s = label.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
  return s.length > 40 ? s.substring(0, 40).replaceAll(RegExp(r'-+$'), '') : s;
}

/// An id for a new preset that is not used yet: "check-disk", then "check-disk-2", "check-disk-3" and so on.
String freshId(String label, Iterable<String> taken) {
  var base = slugId(label);
  if (base.isEmpty) base = 'preset';
  final used = taken.toSet();
  if (!used.contains(base)) return base;
  for (var n = 2; n < 100; n++) {
    final tail = '-$n';
    final c = (base.length + tail.length > 40 ? base.substring(0, 40 - tail.length) : base) + tail;
    if (!used.contains(c)) return c;
  }
  return base;
}

/// What is wrong with a draft, in plain words, or null when it can be sent. The panel still makes the final decision.
String? draftProblem({required String label, required String command, required String timeoutText}) {
  if (label.trim().isEmpty) return 'Give the preset a name.';
  final s = splitCommandLine(command);
  if (s.error != null) return 'Command: ${s.error}.';
  if (s.parts.isEmpty) return 'Type the command to run.';
  if (!s.parts.first.startsWith('/')) return 'Start the command with the full path of a program, for example /usr/bin/df.';
  final t = int.tryParse(timeoutText.trim());
  if (t == null || t < 1 || t > 25) return 'The time limit is 1 to 25 seconds.';
  return null;
}
