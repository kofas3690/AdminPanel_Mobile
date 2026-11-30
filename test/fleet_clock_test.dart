import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/clock.dart';
import 'package:adminpanel_mobile/health.dart';
import 'package:adminpanel_mobile/models.dart';
import 'package:adminpanel_mobile/profiles.dart';

/// Clocks in Fleet overview (app 0.48.0, panel 6.66.0 and 6.67.0).
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];
Summary sum() => Summary(hostname: 'h', os: 'Ubuntu', role: 'admin', uptime: 100, cpu: null, mem: null, disk: null,
    critical: 0, warning: 0, alerts: const [], alertsKnown: true, rebootRequired: false, readOnly: false, backupLine: null);
ServerProfile prof(String id) => ServerProfile(id: id, name: id, pairing: Pairing('h:1', 'AA:BB', 'tok', 'u', 'admin', 'p', false));
FleetEntry up(ClockHealth? k, int? skew) => FleetEntry(prof('a'), summary: sum(), health: healthScore(sum()), clock: k, clockSkew: skew);

void main() {
  test('the skew from the server\'s time and the middle of the request', () {
    const t0 = 1796077386000; // 30 Nov 2026, this phone's milliseconds
    expect(clockSkewFrom(1796077386, t0, t0 + 2000), -1); // the middle is 1 s later
    expect(clockSkewFrom(1796077387 - 18332, t0, t0 + 2000), -18332);
    expect(clockSkewFrom(null, 0, 1), isNull);
    expect(clockSkewFrom(1000, 0, 20000), isNull); // a 20-second request says little
    expect(skewWords(-18332), '5 h 5 min behind');
    expect(skewWords(150), '2 min ahead of');
    expect(skewWords(-30), '30 s behind');
  });

  test('the line on a card: the server\'s own verdict first, then the phone\'s comparison', () {
    final far = ClockHealth.tryParse(body('clock_far_666'))!;
    final ok = ClockHealth.tryParse(body('clock_ok_666'))!;
    expect(up(far, 0).clockLine, startsWith('The clock is 5.1 hours behind'));
    expect(up(ok, 3).clockLine, isNull);
    expect(up(ok, -300).clockLine, 'Its clock is 5 min behind this phone\'s');
    expect(up(ok, 200).clockLine, 'Its clock is 3 min ahead of this phone\'s');
    expect(up(ok, null).clockLine, isNull);
    expect(up(null, -9999).clockLine, isNull); // an older panel: nothing said
    expect(FleetEntry(prof('b'), problem: 'offline', clock: far).clockLine, isNull);
  });

  test('the fleet clock alert', () {
    expect(isFleetClockEvent('fleet_clock'), isTrue);
    expect(isClockEvent('fleet_clock'), isFalse); // it is about another server, so it does not open this one's Clock screen
  });
}
