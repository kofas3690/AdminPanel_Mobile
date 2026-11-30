import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/fleet_schedule.dart';

/// Scheduled updates on the phone (panel 6.64.0, app 0.46.0): a real answer from the panel's own code, and odd values.
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];
Map<String, dynamic> env(Map<String, dynamic> data) => {'ok': true, 'data': data};

void main() {
  test('a real answer', () {
    final s = FleetSchedule.tryParse(body('fleet_schedule_664'))!;
    expect(s.enabled, isTrue);
    expect(s.day, 'daily');
    expect(s.time, '04:30');
    expect(s.headline, startsWith('Every day at 04:30'));
    expect(s.next, isNotNull);
    expect(s.lastAt, 1764563400);
    expect(s.lastCount, 1);
    expect(s.lastNote, startsWith('Started: debian1.'));
    expect(s.batchState, 'finished');
    expect(s.batchScheduled, isTrue);
    expect(s.batchLine, '');
    expect(s.relevant, isTrue);
  });

  test('off, nothing on the remote list: not shown', () {
    final s = FleetSchedule.tryParse(env({'enabled': false, 'day': 'sun', 'time': '03:00', 'machines': 0, 'batch': {'state': 'none'}}))!;
    expect(s.headline, 'Off');
    expect(s.relevant, isFalse);
  });

  test('a run going on', () {
    final s = FleetSchedule.tryParse(env({'enabled': true, 'day': 'sun', 'time': '03:00', 'tz': 'GMT', 'machines': 3,
      'batch': {'state': 'running', 'at': 1, 'names': ['debian1', 'hub', 'member'], 'scheduled': true}}))!;
    expect(s.headline, 'Sunday at 03:00 (GMT)');
    expect(s.batchRunning, isTrue);
    expect(s.batchLine, 'Updating 2 of 3: hub');
  });

  test('odd values are left out, never invented', () {
    expect(FleetSchedule.tryParse(env({'day': 'sun'})), isNull);
    expect(FleetSchedule.tryParse({'ok': false}), isNull);
    final s = FleetSchedule.tryParse(env({'enabled': true, 'day': 'funday', 'time': '25:99', 'machines': -2, 'next': 'soon',
      'last': {'at': 'x', 'note': 5}, 'batch': {'state': 'exploded', 'at': 9, 'names': [1, 'a']}}))!;
    expect(s.day, 'sun');
    expect(s.time, '03:00');
    expect(s.machines, 0);
    expect(s.next, isNull);
    expect(s.lastAt, isNull);
    expect(s.lastNote, '');
    expect(s.batchState, 'none');
    expect(s.batchNames, ['a']);
  });

  test('when, in the phone\'s time', () {
    final t = DateTime(2026, 12, 6, 3, 0).millisecondsSinceEpoch ~/ 1000;
    expect(scheduleWhen(t), 'Sun 6 Dec 03:00');
  });
}
