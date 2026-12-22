import 'models.dart';

/// The free-space overview (panel 6.27.0, contract section 21). Read only: the phone shows what could give space back and where
/// to do it; cleaning up stays on the web panel. Tolerant parsers: an odd field is "unknown", never invented.
int _i(Object? v) => v is num && v.isFinite ? v.toInt() : 0;
String _s(Object? v) => v is String ? v : '';

class FreeSpaceIdea {
  final String id, title, detail, where;
  final int bytes;
  final bool available;
  final bool cleanable; // 0.75.8 (panel 7.9.81): this phone may clean it itself, with one tap
  final List<String> examples; // a few package names, for the unused-packages idea
  const FreeSpaceIdea({required this.id, required this.title, this.detail = '', this.where = '', this.bytes = 0, this.available = false, this.cleanable = false, this.examples = const []});

  static FreeSpaceIdea? tryParse(Object? j) {
    if (j is! Map || j['id'] is! String || (j['id'] as String).isEmpty) return null;
    final ex = j['examples'];
    return FreeSpaceIdea(
      id: j['id'] as String,
      title: _s(j['title']).isEmpty ? j['id'] as String : _s(j['title']),
      detail: _s(j['detail']),
      where: _s(j['where']),
      bytes: _i(j['bytes']),
      available: j['available'] == true,
      cleanable: j['cleanable'] == true && j['available'] == true && cleanableIds.contains(j['id']),
      examples: ex is List ? [for (final e in ex) if (e is String) e].take(8).toList() : const [],
    );
  }
}

/// The ideas a phone may ever clean itself (panel 7.9.81): caches and reports only. Anything else the panel might call
/// cleanable is shown, never offered.
const cleanableIds = {'apt_cache', 'kits', 'crash'};

/// The answer after a clean-up from the phone.
class FreeSpaceCleaned {
  final String result;
  final int freedBytes, free;
  const FreeSpaceCleaned(this.result, this.freedBytes, this.free);
  static FreeSpaceCleaned? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['result'] is! String) return null;
    return FreeSpaceCleaned(d['result'] as String, _i(d['freed_bytes']), _i(d['free']));
  }
}

class FreeSpace {
  final int total, free, used;
  final double? percent; // null when the panel could not measure the disk
  final List<FreeSpaceIdea> ideas;
  final String? removableError; // why apt could not say what is unused, if it could not
  const FreeSpace({this.total = 0, this.free = 0, this.used = 0, this.percent, this.ideas = const [], this.removableError});

  static FreeSpace? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['disk'] is! Map || d['ideas'] is! List) return null;
    final disk = d['disk'] as Map;
    final ideas = <FreeSpaceIdea>[];
    for (final e in d['ideas'] as List) {
      final i = FreeSpaceIdea.tryParse(e);
      if (i != null) ideas.add(i);
      if (ideas.length >= 12) break; // the panel sends up to seven; this only bounds a misbehaving server
    }
    final p = disk['percent'];
    final err = _s(d['removable_error']);
    return FreeSpace(
      total: _i(disk['total']), free: _i(disk['free']), used: _i(disk['used']),
      percent: p is num && p.isFinite ? p.toDouble().clamp(0.0, 100.0).toDouble() : null,
      ideas: ideas, removableError: err.isEmpty ? null : err,
    );
  }

  /// What can be given back right now: the sizes of the ideas that are available.
  int get reclaimable => ideas.where((i) => i.available).fold(0, (a, i) => a + i.bytes);
}
