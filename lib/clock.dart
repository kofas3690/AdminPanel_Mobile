import 'models.dart';

/// The server's clock (panel 6.66.0, contract section 34; app 0.47.0): the same as the Date & time page's warning box.
/// A tolerant parser: an odd value is left out, never invented.
const clockProblems = ['', 'off', 'far', 'unsynced'];
const clockServices = ['chrony', 'systemd-timesyncd', 'ntpsec', 'ntp', 'openntpd'];

/// The clock alerts (panel 6.65.0). They open the clock screen.
bool isClockEvent(String type) => type == 'clock_wrong' || type == 'clock_ntp_off' || type == 'clock_unsynced';

String _s(Object? v, int n) => v is String ? (v.length > n ? v.substring(0, n) : v) : '';
int? _int(Object? v) => v is int ? v : null;

class ClockHealth {
  final bool available, ntp, synced;
  final int? now;
  final String timezone, service, problem, title, hint;
  final int? rtcOffset; // seconds the clock is ahead of the hardware clock; negative: behind
  final int? sourcesUsable, sourcesTotal; // chrony's time servers
  const ClockHealth({this.available = false, this.ntp = false, this.synced = false, this.now, this.timezone = '', this.service = '',
      this.problem = '', this.title = '', this.hint = '', this.rtcOffset, this.sourcesUsable, this.sourcesTotal});

  static ClockHealth? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['available'] is! bool) return null;
    final src = d['sources'] is Map ? d['sources'] as Map : null;
    final u = src == null ? null : _int(src['usable']), t = src == null ? null : _int(src['total']);
    final ok = u != null && t != null && u >= 0 && t >= u;
    final p = _s(d['problem'], 10), svc = _s(d['service'], 32);
    return ClockHealth(
      available: d['available'] as bool,
      ntp: d['ntp'] == true,
      synced: d['synced'] == true,
      now: _int(d['now']),
      timezone: _s(d['timezone'], 64),
      service: clockServices.contains(svc) ? svc : '',
      problem: clockProblems.contains(p) ? p : '',
      title: _s(d['title'], 200),
      hint: _s(d['hint'], 600),
      rtcOffset: _int(d['rtc_offset']),
      sourcesUsable: ok ? u : null,
      sourcesTotal: ok ? t : null,
    );
  }

  bool get hasProblem => problem.isNotEmpty;

  /// The words on the pill.
  String get word => !available ? 'Unknown' : switch (problem) {
        'off' => 'Network time off',
        'far' => 'Wrong',
        'unsynced' => 'Not synchronized',
        _ => synced ? 'Synchronized' : 'Not synchronized yet',
      };

  /// ok | warn | muted
  String get tone => !available ? 'muted' : hasProblem ? 'warn' : synced ? 'ok' : 'muted';

  /// The line at the top.
  String get headline {
    if (!available) return 'This server cannot tell (no timedatectl, as in a container)';
    if (hasProblem && title.isNotEmpty) return title;
    if (synced) return 'The clock is synchronized${service.isEmpty ? '' : ' by $service'}';
    if (!ntp) return 'Network time is off';
    return 'Network time is on; the clock is not synchronized yet';
  }

  /// "5 h 5 min behind", "12 s ahead of", "the same as"
  String? get offsetWords {
    final o = rtcOffset;
    if (o == null) return null;
    final a = o.abs();
    if (a < 2) return 'The same as the hardware clock';
    final amount = a < 120 ? '$a s' : a < 7200 ? '${a ~/ 60} min' : '${a ~/ 3600} h ${a % 3600 ~/ 60} min';
    return '$amount ${o < 0 ? 'behind' : 'ahead of'} the hardware clock';
  }

  /// "0 of 5 usable" with chrony.
  String? get sourcesWords => sourcesTotal == null ? null : '$sourcesUsable of $sourcesTotal usable';

  /// Setting the clock from the hardware clock is only offered (and only allowed by the server) while not synchronized.
  bool get fromRtcMakesSense => available && !synced;
}

class ClockFixed {
  final String action;
  final ClockHealth clock;
  const ClockFixed(this.action, this.clock);

  static ClockFixed? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null) return null;
    final a = _s(d['action'], 10);
    final c = ClockHealth.tryParse({'ok': true, 'data': d['clock']});
    if (!(a == 'resync' || a == 'from-rtc') || c == null) return null;
    return ClockFixed(a, c);
  }
}

/// More than this many seconds apart, sign-in codes fail (the panel uses the same 2 minutes).
const clockFar = 120;

/// The fleet clock alert (panel 6.67.0): another server on that server's Servers page has a clock that is off. It opens Fleet overview.
bool isFleetClockEvent(String type) => type == 'fleet_clock';

/// Seconds the server's clock ([serverNow], from its answer) is ahead of this phone's, taking the middle of the request
/// ([t0Ms] to [t1Ms], this phone's milliseconds) as the moment it answered. null when the server sent no time, or the
/// request took so long (over 10 s) that the answer says little.
int? clockSkewFrom(int? serverNow, int t0Ms, int t1Ms) {
  if (serverNow == null || serverNow <= 0 || t1Ms < t0Ms || t1Ms - t0Ms > 10000) return null;
  return (serverNow - (t0Ms + t1Ms) / 2000).round();
}

/// "5 h 5 min behind", "3 min ahead of", "30 s behind"
String skewWords(int s) {
  final a = s.abs();
  final amount = a < 120 ? '$a s' : a < 7200 ? '${a ~/ 60} min' : '${a ~/ 3600} h ${a % 3600 ~/ 60} min';
  return '$amount ${s < 0 ? 'behind' : 'ahead of'}';
}
