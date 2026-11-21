import 'models.dart';

/// Command presets (panel 6.11.0, contract section 16). Tolerant parsers: an odd field is "unknown", never invented.
/// The phone never sends a command: it only names a preset the administrator defined on the server.
int? _i(Object? v) => v is num && v.isFinite ? v.toInt() : null;
String _s(Object? v) => v is String ? v : '';

const maxPresets = 40; // the panel allows 20; this only bounds a misbehaving server
const maxPresetOutput = 4000;

class Preset {
  final String id, label, description, kind, note;
  final int timeout;
  final bool adminOnly, canRun;
  const Preset({required this.id, required this.label, this.description = '', this.kind = 'changes', this.note = '', this.timeout = 20, this.adminOnly = false, this.canRun = false});

  /// "safe" presets only read; anything else (including an unknown kind) is treated as changing something.
  bool get safe => kind == 'safe';

  static Preset? tryParse(Object? j) {
    if (j is! Map || j['id'] is! String || (j['id'] as String).isEmpty) return null;
    final label = _s(j['label']).trim();
    return Preset(
      id: j['id'] as String, label: label.isEmpty ? j['id'] as String : label, description: _s(j['description']), kind: _s(j['kind']).isEmpty ? 'changes' : _s(j['kind']),
      note: _s(j['note']), timeout: _i(j['timeout']) ?? 20, adminOnly: j['admin_only'] == true, canRun: j['can_run'] == true,
    );
  }
}

class PresetsOverview {
  final List<Preset> presets;
  final int skipped, maxSeconds;
  const PresetsOverview({this.presets = const [], this.skipped = 0, this.maxSeconds = 25});

  static PresetsOverview? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['presets'] is! List) return null;
    final out = <Preset>[];
    for (final e in d['presets'] as List) {
      final p = Preset.tryParse(e);
      if (p != null) out.add(p);
      if (out.length >= maxPresets) break;
    }
    return PresetsOverview(presets: out, skipped: _i(d['skipped']) ?? 0, maxSeconds: _i(d['max_seconds']) ?? 25);
  }
}

/// What came back from running one preset. A command that failed is a normal answer ([ok] false), not an error.
class PresetResult {
  final String id, label, output;
  final bool ok;
  final int code;
  final double seconds;
  const PresetResult({required this.id, required this.label, required this.ok, required this.code, required this.output, required this.seconds});

  bool get timedOut => code == 124;

  static PresetResult? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['id'] is! String || d['ok'] is! bool) return null;
    var out = _s(d['output']);
    if (out.length > maxPresetOutput) out = out.substring(0, maxPresetOutput);
    return PresetResult(
      id: d['id'] as String, label: _s(d['label']).isEmpty ? d['id'] as String : _s(d['label']), ok: d['ok'] as bool,
      code: _i(d['code']) ?? -1, output: out, seconds: d['seconds'] is num ? (d['seconds'] as num).toDouble() : 0,
    );
  }
}
