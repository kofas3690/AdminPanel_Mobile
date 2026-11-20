import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/maintenance.dart';
import 'package:adminpanel_mobile/models.dart';

/// Answers produced by the panel's own 6.8.0 route code (test/fixtures/README.md).
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];
Map<String, dynamic> env(Map<String, dynamic> data) => {'ok': true, 'data': data};

void main() {
  group('maintenance overview', () {
    test('nothing planned', () {
      final o = MaintOverview.tryParse(body('maintenance_empty'))!;
      expect(o.active, isNull);
      expect(o.muting, isFalse);
      expect(o.upcoming, isEmpty);
      expect(o.past, isEmpty);
      expect(o.serverNow, greaterThan(1700000000));
    });

    test('a window in progress holds alerts', () {
      final o = MaintOverview.tryParse(body('maintenance_active'))!;
      expect(o.active!.active, isTrue);
      expect(o.muting, isTrue);
      expect(o.active!.reason, 'Kernel update');
      expect(o.active!.minutes, 30);
      expect(o.active!.secondsLeft, greaterThan(1700));
      expect(o.active!.by, 'boss');
    });

    test('finished windows keep how many alerts they held', () {
      final o = MaintOverview.tryParse(body('maintenance_done'))!;
      expect(o.active, isNull);
      expect(o.past.single.state, 'done');
      expect(o.past.single.held, 2);
    });

    test('planned, cancelled and finished windows', () {
      final o = MaintOverview.tryParse(body('maintenance_scheduled'))!;
      expect(o.upcoming.single.scheduled, isTrue);
      expect(o.upcoming.single.reason, 'Disk swap');
      expect(o.muting, isFalse);
      expect(o.past.any((w) => w.cancelled), isFalse); // the cancel happens after this snapshot
    });

    test('the start answer is a window', () {
      final w = MaintWindow.tryParse(envelopeData(body('maintenance_started')));
      expect(w!.active, isTrue);
      expect(w.id, 1);
    });

    test('muting is only believed together with an active window', () {
      expect(MaintOverview.tryParse(env({'muting': true, 'active': null, 'upcoming': [], 'past': []}))!.muting, isFalse);
      final odd = {'id': 1, 'state': 'something-new', 'start': 1, 'end': 2};
      final o = MaintOverview.tryParse(env({'muting': true, 'active': odd, 'upcoming': [], 'past': []}))!;
      expect(o.active, isNull); // an unknown state is never shown as "in progress"
      expect(o.muting, isFalse);
    });

    test('tolerates junk and bounds a huge list', () {
      final rows = [for (var i = 0; i < 200; i++) {'id': i, 'state': 'done', 'start': i, 'end': i + 1}, 'junk', {'id': 'x'}];
      final o = MaintOverview.tryParse(env({'active': 7, 'upcoming': 'x', 'past': rows}))!;
      expect(o.past.length, maxWindows);
      expect(o.upcoming, isEmpty);
      expect(o.active, isNull);
      expect(MaintOverview.tryParse(null), isNull);
      expect(MaintOverview.tryParse({'ok': false}), isNull);
      expect(MaintOverview.tryParse(env({'nope': 1})), isNull);
    });
  });

  group('dependents', () {
    test('real answer: running first, a plain warning', () {
      final d = Dependents.tryParse(body('units_dependents'))!;
      expect(d.items.first.name, 'adminpanel.service');
      expect(d.running, 1);
      expect(d.total, 2);
      expect(d.warning, '1 running service depends on this: adminpanel.service.');
    });

    test('nothing running means no warning', () {
      expect(Dependents.tryParse(env({'dependents': [], 'running': 0, 'total': 0}))!.warning, isNull);
      expect(Dependents.tryParse(env({'dependents': [{'name': 'a.service', 'active': 'inactive'}]}))!.warning, isNull);
    });

    test('long lists are shortened', () {
      final items = [for (var i = 0; i < 7; i++) {'name': 's$i.service', 'active': 'active'}];
      final w = Dependents.tryParse(env({'dependents': items, 'running': 7}))!.warning!;
      expect(w, startsWith('7 running services depend on this: s0.service, s1.service, s2.service, s3.service'));
      expect(w, endsWith('and 3 more.'));
    });

    test('junk is rejected or skipped', () {
      expect(Dependents.tryParse(null), isNull);
      expect(Dependents.tryParse(env({'dependents': 'x'})), isNull);
      expect(Dependents.tryParse(env({'dependents': [1, {'x': 1}, {'name': 'ok.service'}]}))!.items.length, 1);
    });
  });

  group('held alerts and rights', () {
    test('muted events are read from the panel and never notify', () {
      final items = ((body('notifications_with_held') as Map)['data'] as Map)['items'] as List;
      final events = [for (final j in items) AppEvent.tryParse(j)!];
      final held = events.where((e) => e.muted).toList();
      expect(held, isNotEmpty);
      expect(held.first.asRead().muted, isTrue);
      expect(composeNotes(held), isEmpty);
      final mixed = composeNotes(events);
      expect(mixed.any((n) => held.any((h) => n.title == h.title)), isFalse);
    });

    test('older panels have no muted field: events are not held', () {
      expect(AppEvent.tryParse({'id': 'evt_000001', 'title': 't'})!.muted, isFalse);
    });

    test('the maintenance capability is read, and defaults to no', () {
      final c = Capabilities.tryParse({'ok': true, 'data': {'capabilities': {'view': true, 'maintenance': true}, 'features': {'maintenance': true}}})!;
      expect(c.maintenance, isTrue);
      expect(c.feature('maintenance'), isTrue);
      expect(Capabilities.tryParse({'ok': true, 'data': {'capabilities': {'view': true}}})!.maintenance, isFalse);
      expect(const Capabilities().maintenance, isFalse);
    });
  });

  test('minutes read naturally', () {
    expect(minutesText(30), '30 min');
    expect(minutesText(60), '1 h');
    expect(minutesText(90), '1 h 30 min');
    expect(minutesText(480), '8 h');
  });
}
