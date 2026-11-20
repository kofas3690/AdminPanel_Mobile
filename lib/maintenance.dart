import 'models.dart';

/// Maintenance windows (panel 6.8.0, contract section 13) and service dependents. Tolerant parsers: an odd field is
/// "unknown", never invented.
int? _i(Object? v) => v is num && v.isFinite ? v.toInt() : null;
String? _s(Object? v) => v is String && v.isNotEmpty ? v : null;

const maxWindows = 50; // the panel sends a handful; this only bounds a misbehaving server
const maxDependents = 100;

class MaintWindow {
  final int id;
  final String state; // scheduled | active | done | cancelled (anything else is shown as-is, never as active)
  final int start, end; // panel clock, Unix seconds
  final int minutes, held;
  final String reason, by;
  final bool mute;
  final int? secondsLeft;
  const MaintWindow({
    required this.id, required this.state, required this.start, required this.end, this.minutes = 0, this.held = 0,
    this.reason = '', this.by = '', this.mute = true, this.secondsLeft,
  });

  bool get active => state == 'active';
  bool get scheduled => state == 'scheduled';
  bool get cancelled => state == 'cancelled';

  static MaintWindow? tryParse(Object? j) {
    if (j is! Map) return null;
    final id = _i(j['id']), start = _i(j['start']), end = _i(j['end']);
    if (id == null || start == null || end == null || j['state'] is! String) return null;
    return MaintWindow(
      id: id, state: j['state'] as String, start: start, end: end, minutes: _i(j['minutes']) ?? 0, held: _i(j['held']) ?? 0,
      reason: _s(j['reason']) ?? '', by: _s(j['by']) ?? '', mute: j['mute'] != false, secondsLeft: _i(j['seconds_left']),
    );
  }
}

class MaintOverview {
  final MaintWindow? active;
  final bool muting;
  final List<MaintWindow> upcoming, past;
  final int serverNow; // the panel's clock when it answered, 0 if the answer did not say
  const MaintOverview({this.active, this.muting = false, this.upcoming = const [], this.past = const [], this.serverNow = 0});

  static List<MaintWindow> _list(Object? v) {
    final out = <MaintWindow>[];
    if (v is List) {
      for (final e in v) {
        final w = MaintWindow.tryParse(e);
        if (w != null) out.add(w);
        if (out.length >= maxWindows) break;
      }
    }
    return out;
  }

  static MaintOverview? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || !d.containsKey('upcoming')) return null;
    final st = json is Map && json['server_time'] is Map ? json['server_time'] as Map : const {};
    final a = MaintWindow.tryParse(d['active']);
    return MaintOverview(
      active: a != null && a.active ? a : null,
      muting: d['muting'] == true && a != null && a.active,
      upcoming: _list(d['upcoming']), past: _list(d['past']), serverNow: _i(st['epoch']) ?? 0,
    );
  }
}

class Dependent {
  final String name, active;
  const Dependent(this.name, this.active);
  bool get running => active == 'active';
}

class Dependents {
  final List<Dependent> items;
  final int running, total;
  final bool truncated;
  const Dependents(this.items, this.running, this.total, this.truncated);

  static Dependents? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['dependents'] is! List) return null;
    final out = <Dependent>[];
    for (final e in d['dependents'] as List) {
      if (e is Map && e['name'] is String) out.add(Dependent(e['name'] as String, '${e['active'] ?? 'unknown'}'));
      if (out.length >= maxDependents) break;
    }
    return Dependents(out, _i(d['running']) ?? out.where((x) => x.running).length, _i(d['total']) ?? out.length, d['truncated'] == true);
  }

  /// One sentence for the confirmation sheet, or null when nothing running depends on the service.
  String? get warning {
    if (running <= 0) return null;
    final names = items.where((x) => x.running).map((x) => x.name).take(4).toList();
    final more = running > names.length ? ' and ${running - names.length} more' : '';
    return '$running running ${running == 1 ? 'service depends' : 'services depend'} on this: ${names.join(', ')}$more.';
  }
}

/// Minutes offered for a new window.
const windowChoices = [30, 60, 120, 240, 480];

String minutesText(int m) => m < 60 ? '$m min' : m % 60 == 0 ? '${m ~/ 60} h' : '${m ~/ 60} h ${m % 60} min';
