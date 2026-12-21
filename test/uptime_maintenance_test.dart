import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/uptime.dart';

/// Answers captured from panel 7.9.50 (tests/test_mobile_uptime_maint.py; see test/fixtures/README.md).
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];

void main() {
  test('a monitor in a window: Maintenance, though the panel says paused for older apps', () {
    final l = UptimeList.tryParse(body('uptime_list_maint_7950'))!;
    final nc = l.monitors.firstWhere((m) => m.name == 'Nextcloud');
    final pg = l.monitors.firstWhere((m) => m.name == 'Postgres');
    expect(nc.status, 'paused');
    expect(nc.inMaintenance, isTrue);
    expect(nc.maintenance!.title, 'Nextcloud upgrade');
    expect(nc.statusWord, 'Maintenance');
    expect(nc.tone, 'info');
    expect(pg.inMaintenance, isFalse);
    expect(l.inMaintenance, 1);
    expect(l.count['paused'], 1);
    expect(l.pausedOnly, 0); // the paused count holds the monitor in maintenance
  });

  test('the windows: on now first, then a weekly one', () {
    final m = UptimeWindows.tryParse(body('uptime_maint_list_7950'))!;
    expect(m.max, 50);
    expect(m.windows.length, 2);
    final now = m.windows.first, wk = m.windows.last;
    expect(now.active, isTrue);
    expect(now.until, isNotNull);
    expect(now.forWhom, 'Nextcloud');
    expect(wk.kind, 'weekly');
    expect(wk.every, 'Sun at 03:00 for 1 h');
    expect(wk.all, isTrue);
    expect(wk.forWhom, 'all monitors');
    expect(wk.next, isNotNull);
    expect(wk.next!.$2 - wk.next!.$1, 3600);
    expect(m.current.length, 2);
  });

  test('started and ended from the phone', () {
    final s = UptimeWindow.tryParse((body('uptime_maint_start_7950') as Map)['data'])!;
    expect(s.active, isTrue);
    expect(s.title, 'Nextcloud upgrade');
    final e = UptimeWindow.tryParse((body('uptime_maint_end_7950') as Map)['data'])!;
    expect(e.id, s.id);
    expect(e.active, isFalse);
    expect(e.over, isTrue);
    expect(UptimeWindows([e], 50, 'UTC').current, isEmpty);
  });

  test('an answer from before 7.9.50 has no maintenance', () {
    final l = UptimeList.tryParse(body('uptime_list_7942'))!;
    expect(l.monitors.every((m) => !m.inMaintenance), isTrue);
    expect(l.pausedOnly, l.count['paused']);
  });

  test('odd answers', () {
    expect(UptimeMaintInfo.tryParse({'id': 'x', 'title': 't', 'until': 1}), isNull);
    expect(UptimeMaintInfo.tryParse({'id': 'aaaaaaaaaaaa', 'title': 't'}), isNull);
    expect(UptimeWindow.tryParse({'id': 'nothex'}), isNull);
    final w = UptimeWindow.tryParse({'id': 'aaaaaaaaaaaa', 'title': 'x', 'kind': 'odd', 'next': [1], 'names': [3, 'a']})!;
    expect(w.kind, 'once');
    expect(w.next, isNull);
    expect(w.names, ['a']);
    expect(UptimeWindows.tryParse({'ok': true, 'data': {'windows': 'x'}}), isNull);
    expect(uptimeMaintDurations.map((d) => d.$1), [15, 30, 60, 120, 240, 480, 1440]);
  });
}
