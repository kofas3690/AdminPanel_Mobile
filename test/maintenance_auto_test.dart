import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/maintenance.dart';

/// Which updates start a maintenance window (panel 7.9.58, on the phone 7.9.59; app 0.71.0): real answers from the
/// panel's own code, and odd values.
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];
Map<String, dynamic> env(Map<String, dynamic> data) => {'ok': true, 'data': data};

void main() {
  test('the defaults: the scheduled updates on, an administrator\'s own off', () {
    final a = MaintAuto.tryParse(body('maint_auto_default_7959'))!;
    expect(a.sources.map((s) => s.id).toList(), ['containers', 'system', 'manual']);
    expect(a.sources.map((s) => s.on).toList(), [true, true, false]);
    expect(a.sources.every((s) => s.window == null), isTrue);
    expect(a.sources.first.title, 'Container and stack automatic updates');
    expect(a.withOne('manual', true), {'containers': true, 'system': true, 'manual': true});
    expect(a.withOne('system', false), {'containers': true, 'system': false, 'manual': false});
  });

  test('after a change from the phone', () {
    final a = MaintAuto.tryParse(body('maint_auto_changed_7959'))!;
    expect(a.sources.map((s) => s.on).toList(), [true, false, true]);
  });

  test('a window on now, started by an update', () {
    final a = MaintAuto.tryParse(body('maint_auto_window_7959'))!;
    final w = a.sources[1].window!;
    expect(w.active, isTrue);
    expect(w.by, 'system');
    expect(startedByUpdate(w), isTrue);
    expect(w.reason, startsWith('Automatic system updates'));
    expect(a.sources[0].window, isNull);
  });

  test('the overview\'s auto list, and windows started by hand', () {
    final o = MaintOverview.tryParse(env({'active': null, 'muting': false, 'upcoming': [], 'past': [], 'auto': ['containers', 'system', 'aliens', 3]}))!;
    expect(o.auto, ['containers', 'system']);
    final old = MaintOverview.tryParse(env({'active': null, 'muting': false, 'upcoming': [], 'past': []}))!;
    expect(old.auto, isEmpty); // a panel before 7.9.58
    final byHand = MaintWindow.tryParse({'id': 3, 'state': 'active', 'start': 1, 'end': 2, 'by': 'boss'})!;
    expect(startedByUpdate(byHand), isFalse);
  });

  test('odd values are left out, never invented', () {
    expect(MaintAuto.tryParse(env({'sources': 'all'})), isNull);
    expect(MaintAuto.tryParse(env({'sources': []})), isNull);
    final a = MaintAuto.tryParse(env({
      'sources': [
        {'id': 'system', 'on': true, 'window': {'id': 9, 'state': 'done', 'start': 1, 'end': 2}},
        {'id': 'system', 'on': false},
        {'id': 'aliens', 'on': true},
        {'id': 'manual', 'on': 'yes'},
        'x',
      ],
    }))!;
    expect(a.sources.length, 1);
    expect(a.sources.first.title, 'system'); // no title: its id
    expect(a.sources.first.window, isNull); // a window that is not on now is not shown as on
    expect(a.withOne('containers', true), {'containers': true, 'system': true, 'manual': false});
  });
}
