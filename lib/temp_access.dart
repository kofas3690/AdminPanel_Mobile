import 'models.dart';

/// Temporary read-only access for another phone (panel 6.11.0, contract section 17).
int? _i(Object? v) => v is num && v.isFinite ? v.toInt() : null;
String _s(Object? v) => v is String ? v : '';

/// The choices the panel offers, in minutes. Used only if the panel does not list its own.
const tempMinutesDefault = [15, 60, 1440];

String tempMinutesWord(int m) => m == 15 ? '15 minutes' : m == 60 ? '1 hour' : m == 1440 ? '24 hours' : m % 60 == 0 ? '${m ~/ 60} hours' : '$m minutes';

class TempAccess {
  final String id, name, by;
  final int created, expires, secondsLeft, lastSeen;
  const TempAccess({required this.id, required this.name, this.by = '', required this.created, required this.expires, required this.secondsLeft, this.lastSeen = 0});

  static TempAccess? tryParse(Object? j) {
    if (j is! Map || j['id'] is! String) return null;
    final exp = _i(j['expires']);
    if (exp == null) return null;
    return TempAccess(id: j['id'] as String, name: _s(j['name']).isEmpty ? 'Guest' : _s(j['name']), by: _s(j['by']), created: _i(j['created']) ?? 0, expires: exp,
        secondsLeft: _i(j['seconds_left']) ?? 0, lastSeen: _i(j['last_seen']) ?? 0);
  }
}

/// A QR that has been made but whose phone has not paired yet.
class TempWaiting {
  final String name;
  final int minutes, codeExpiresIn;
  const TempWaiting({required this.name, required this.minutes, required this.codeExpiresIn});
}

class TempOverview {
  final List<int> options;
  final int max;
  final List<TempAccess> active;
  final List<TempWaiting> waiting;
  const TempOverview({this.options = tempMinutesDefault, this.max = 3, this.active = const [], this.waiting = const []});

  bool get full => active.length + waiting.length >= max;

  static TempOverview? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['active'] is! List) return null;
    final opts = <int>[if (d['options'] is List) for (final o in d['options'] as List) if (o is int && o > 0 && o <= 10080) o];
    final active = <TempAccess>[];
    for (final e in d['active'] as List) {
      final a = TempAccess.tryParse(e);
      if (a != null) active.add(a);
      if (active.length >= 20) break;
    }
    final waiting = <TempWaiting>[];
    if (d['waiting'] is List) {
      for (final e in d['waiting'] as List) {
        if (e is! Map) continue;
        waiting.add(TempWaiting(name: _s(e['name']), minutes: _i(e['minutes']) ?? 0, codeExpiresIn: _i(e['code_expires_in']) ?? 0));
        if (waiting.length >= 20) break;
      }
    }
    return TempOverview(options: opts.isEmpty ? tempMinutesDefault : opts, max: _i(d['max']) ?? 3, active: active, waiting: waiting);
  }
}

/// The QR the panel just made. [qr] is the module grid (true = dark); the code and payload are secrets: show them, never store them.
class TempCreated {
  final String code, host, name;
  final int minutes, expiresIn;
  final List<List<bool>> qr;
  const TempCreated({required this.code, required this.host, required this.name, required this.minutes, required this.expiresIn, required this.qr});

  /// Null unless the grid is a sensible square (so a broken answer can never draw a broken, unscannable code).
  static List<List<bool>>? parseGrid(Object? v) {
    if (v is! List || v.length < 17 || v.length > 177) return null;
    final out = <List<bool>>[];
    for (final row in v) {
      if (row is! List || row.length != v.length) return null;
      out.add([for (final c in row) c == true || c == 1]);
    }
    return out;
  }

  static TempCreated? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['code'] is! String) return null;
    final grid = parseGrid(d['qr']);
    if (grid == null) return null;
    return TempCreated(code: d['code'] as String, host: _s(d['host']), name: _s(d['name']), minutes: _i(d['minutes']) ?? 0, expiresIn: _i(d['expires_in']) ?? 600, qr: grid);
  }
}
