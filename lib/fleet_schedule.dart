import 'models.dart';

/// Scheduled updates of a server's servers (panel 6.64.0, contract section 33; app 0.46.0).
/// A tolerant parser: an odd value is left out, never invented.
const scheduleDays = ['daily', 'mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];
const scheduleDayNames = {
  'daily': 'Every day', 'mon': 'Monday', 'tue': 'Tuesday', 'wed': 'Wednesday', 'thu': 'Thursday', 'fri': 'Friday', 'sat': 'Saturday', 'sun': 'Sunday',
};
final scheduleTimeRe = RegExp(r'^([01]\d|2[0-3]):([0-5]\d)$');

String _s(Object? v, int n) => v is String ? (v.length > n ? v.substring(0, n) : v) : '';

class FleetSchedule {
  final bool enabled;
  final String day, time, tz;
  final int? next; // epoch seconds
  final int? lastAt;
  final String lastNote;
  final int lastCount;
  final int machines; // servers on that server's remote list
  final String batchState; // none | running | finished
  final int batchAt;
  final List<String> batchNames;
  final String batchNote;
  final bool batchScheduled;
  const FleetSchedule({this.enabled = false, this.day = 'sun', this.time = '03:00', this.tz = '', this.next, this.lastAt, this.lastNote = '',
      this.lastCount = 0, this.machines = 0, this.batchState = 'none', this.batchAt = 0, this.batchNames = const [], this.batchNote = '', this.batchScheduled = false});

  static FleetSchedule? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['enabled'] is! bool) return null;
    final last = d['last'] is Map ? d['last'] as Map : null;
    final b = d['batch'] is Map ? d['batch'] as Map : const {};
    final day = _s(d['day'], 8), time = _s(d['time'], 5);
    final st = _s(b['state'], 10);
    return FleetSchedule(
      enabled: d['enabled'] as bool,
      day: scheduleDays.contains(day) ? day : 'sun',
      time: scheduleTimeRe.hasMatch(time) ? time : '03:00',
      tz: _s(d['tz'], 10),
      next: d['next'] is int ? d['next'] as int : null,
      lastAt: last != null && last['at'] is int ? last['at'] as int : null,
      lastNote: last != null ? _s(last['note'], 600) : '',
      lastCount: last != null && last['count'] is int ? last['count'] as int : 0,
      machines: d['machines'] is int && (d['machines'] as int) >= 0 ? d['machines'] as int : 0,
      batchState: const ['none', 'running', 'finished'].contains(st) ? st : 'none',
      batchAt: b['at'] is int ? b['at'] as int : 0,
      batchNames: [for (final x in (b['names'] is List ? b['names'] as List : const [])) if (x is String) x.length > 64 ? x.substring(0, 64) : x].take(50).toList(),
      batchNote: _s(b['note'], 600),
      batchScheduled: b['scheduled'] == true,
    );
  }

  /// Whether this server has anything to show: servers on its remote list, or a schedule switched on.
  bool get relevant => machines > 0 || enabled;

  bool get batchRunning => batchState == 'running';

  /// "Sunday at 03:00 (GMT)" or "Off"
  String get headline => enabled ? '${scheduleDayNames[day]} at $time${tz.isEmpty ? '' : ' ($tz)'}' : 'Off';

  /// "Updating 2 of 3: hub" while a run goes on.
  String get batchLine {
    if (!batchRunning || batchNames.isEmpty) return '';
    final i = batchAt.clamp(0, batchNames.length - 1);
    return 'Updating ${i + 1} of ${batchNames.length}: ${batchNames[i]}';
  }
}

const _wd = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _mo = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// "Sun 7 Dec 03:00" in the phone's own time.
String scheduleWhen(int epoch) {
  final t = DateTime.fromMillisecondsSinceEpoch(epoch * 1000);
  String two(int n) => n.toString().padLeft(2, '0');
  return '${_wd[t.weekday - 1]} ${t.day} ${_mo[t.month - 1]} ${two(t.hour)}:${two(t.minute)}';
}
