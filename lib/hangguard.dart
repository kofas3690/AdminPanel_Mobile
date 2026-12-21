import 'models.dart' show envelopeData;

/// The Hang guard (panel 7.9.57, contract section 47; the web's Hang guard page of 7.9.48; app 0.70.0): how the last boot
/// ended, and the three protections that keep a server from freezing. A tolerant parser: an odd value is left out, never
/// invented.

String _s(Object? v, int n) => v is String ? (v.length > n ? v.substring(0, n) : v) : '';
int? _int(Object? v) => v is int ? v : null;

const hangKinds = {
  'memory': 'Out of memory',
  'lockup': 'Processor stuck',
  'hung': 'Task blocked',
  'kernel': 'Kernel error',
  'disk': 'Disk errors',
};
const hangItems = ['earlyoom', 'restart', 'journal'];

/// One line of the log that says why the boot ended.
class HangSign {
  final int t;
  final String kind, message, source;
  const HangSign(this.t, this.kind, this.message, this.source);
  static HangSign? tryParse(Object? v) {
    if (v is! Map || _int(v['t']) == null) return null;
    final k = _s(v['kind'], 10);
    return HangSign(v['t'] as int, hangKinds.containsKey(k) ? k : '', _s(v['m'], 300), _s(v['u'], 80));
  }

  String get kindWord => hangKinds[kind] ?? 'Sign';
}

/// How the boot before this one ended.
class LastBoot {
  final bool known, clean;
  final int? start, end;
  final int boots;
  final String title, detail;
  final List<String> kinds;
  final List<HangSign> signs;
  const LastBoot({this.known = false, this.clean = false, this.start, this.end, this.boots = 0, this.title = '', this.detail = '',
      this.kinds = const [], this.signs = const []});

  static LastBoot tryParse(Object? v) {
    if (v is! Map) return const LastBoot();
    final kinds = v['kinds'] is List ? [for (final k in v['kinds'] as List) if (k is String && hangKinds.containsKey(k)) k] : <String>[];
    final signs = v['signs'] is List ? (v['signs'] as List).take(10).map(HangSign.tryParse).whereType<HangSign>().toList() : <HangSign>[];
    return LastBoot(known: v['known'] == true, clean: v['clean'] == true, start: _int(v['start']), end: _int(v['end']),
        boots: _int(v['boots']) ?? 0, title: _s(v['title'], 100), detail: _s(v['detail'], 400), kinds: kinds, signs: signs);
  }

  /// It stopped without shutting down (the panel then sends a title).
  bool get stopped => known && !clean && title.isNotEmpty;

  /// The journal window to open: the last 10 minutes before it stopped, and a minute after.
  List<int>? get logWindow => stopped && end != null ? [end! - 600, end! + 60] : null;
}

class Protection {
  final String id, title, detail, note;
  final bool on, available;
  const Protection(this.id, this.title, this.on, this.available, this.detail, this.note);
  static Protection? tryParse(Object? v) {
    if (v is! Map) return null;
    final id = _s(v['id'], 20);
    if (!hangItems.contains(id) || v['on'] is! bool) return null;
    return Protection(id, _s(v['title'], 80), v['on'] as bool, v['available'] != false, _s(v['detail'], 300), _s(v['note'], 300));
  }
}

class HangGuard {
  final int? boot;
  final LastBoot lastBoot;
  final List<Protection> protections;
  final List<String> todo;
  final int? memoryMb, swapMb;
  final bool watchdogDevice;
  final String watchdogRuntime;
  const HangGuard({this.boot, this.lastBoot = const LastBoot(), this.protections = const [], this.todo = const [], this.memoryMb, this.swapMb,
      this.watchdogDevice = false, this.watchdogRuntime = ''});

  static HangGuard? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['protections'] is! List) return null;
    final prot = (d['protections'] as List).map(Protection.tryParse).whereType<Protection>().toList();
    final ids = {for (final p in prot) p.id};
    final todo = d['todo'] is List ? [for (final t in d['todo'] as List) if (t is String && ids.contains(t)) t] : <String>[];
    final w = d['watchdog'] is Map ? d['watchdog'] as Map : const {};
    return HangGuard(boot: _int(d['boot']), lastBoot: LastBoot.tryParse(d['last_boot']), protections: prot, todo: todo,
        memoryMb: _int(d['memory_mb']), swapMb: _int(d['swap_mb']), watchdogDevice: w['device'] == true, watchdogRuntime: _s(w['runtime'], 20));
  }

  Protection? item(String id) {
    for (final p in protections) {
      if (p.id == id) return p;
    }
    return null;
  }

  /// The headline: how the last boot ended, or how protected the server is.
  String get headline {
    if (lastBoot.stopped) return lastBoot.title;
    final on = protections.where((p) => p.on).length;
    if (on == protections.length && protections.isNotEmpty) return 'All protections are on';
    return '$on of ${protections.length} protections on';
  }

  /// ok: all on and the last boot ended cleanly; warn: something to do; bad: the last boot stopped.
  String get tone => lastBoot.stopped ? 'bad' : todo.isEmpty ? 'ok' : 'warn';

  /// A small server is where earlyoom matters most (the web says the same).
  bool get small => (memoryMb ?? 0) > 0 && memoryMb! <= 2048;
}
