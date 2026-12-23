import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/health.dart';
import 'package:adminpanel_mobile/models.dart';
import 'package:adminpanel_mobile/profiles.dart';

/// 0.76.13: the disk forecast across the fleet (panel 7.9.91 on each server): which servers' disks fill within a month,
/// soonest first. The summary is a real one from the panel (tests/test_disk_forecast.py).
Map<String, dynamic> base() =>
    Map<String, dynamic>.from((jsonDecode(File('test/fixtures/summary_forecast_791.json').readAsStringSync()) as Map)['body'] as Map);

FleetEntry server(String name, Object? forecast) {
  final s = Summary.fromJson({...base(), 'disk_forecast': forecast});
  return FleetEntry(ServerProfile(id: name, name: name, pairing: Pairing('10.1.2.3:8443', 'AA:BB', 'T', 'u', 'admin', 'p', false)),
      summary: s, health: healthScore(s));
}

void main() {
  test('soonest first, only within a month, only reachable servers', () {
    final l = [
      server('Files', {'state': 'filling', 'days_left': 20.0}),
      server('Web', {'state': 'filling', 'days_left': 12.0}),
      server('Db', {'state': 'filling', 'days_left': 43.0}),
      server('Mail', {'state': 'steady'}),
      server('Old', null), // an older panel
      FleetEntry(ServerProfile(id: 'x', name: 'Down', pairing: Pairing('10.1.2.4:8443', 'AA', 'T', 'u', 'admin', 'p', false)), problem: 'offline'),
    ];
    expect(diskSoon(l).map((e) => e.server.name).toList(), ['Web', 'Files']);
    expect(diskSoonLine(l), "2 servers' disks would be full within a month. Web first, in ~12 days.");
    expect(diskSoonLine([l[1], l[2]]), "Web's disk would be full in ~12 days at last week's rate.");
    expect(diskSoonLine([l[2], l[3], l[4], l[5]]), isNull);
    expect(diskSoonLine(const []), isNull);
  });

  test('the real summary: 43 days away is not within a month', () {
    expect(diskSoon([server('Real', base()['disk_forecast'])]), isEmpty);
  });
}
