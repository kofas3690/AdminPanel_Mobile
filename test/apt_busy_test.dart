import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/apt_busy.dart';

/// Who is holding apt (panel 6.57.0, app 0.43.0): a real answer from the panel's own code, and odd values.
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];
Map<String, dynamic> env(Map<String, dynamic> data) => {'ok': true, 'data': data};

void main() {
  test('a real answer: the paused apt, the panel job left out of the box', () {
    final b = AptBusy.tryParse(body('apt_busy_657'))!;
    expect(b.free, isFalse);
    expect([for (final x in b.busy) x.pid], [103, 300, 4242, 7]);
    expect([for (final x in b.others) x.pid], [103, 4242, 7]);
    expect(b.headline, '3 other programs are using apt');
    final x = b.busy.first;
    expect(x.kind, 'stopped');
    expect(x.word, 'Paused (Ctrl+Z)');
    expect(x.needsYou, isTrue);
    expect(x.title, 'apt in terminal pts/2');
    expect(x.detail, 'process 103, as root, started by kofas, for 10 min, holds the dpkg frontend, dpkg and downloads locks');
    expect(x.hint, contains('type fg'));
    expect(x.command, startsWith('apt install ./adminpanel/dist/'));
    final h = b.busy[2];
    expect(h.kind, 'hidden');
    expect(h.title, 'A program');
    expect(h.detail, 'process 4242, holds the dpkg frontend lock');
  });

  test('free, and only the panel job', () {
    expect(AptBusy.tryParse(env({'free': true, 'busy': []}))!.headline, 'apt is free');
    final p = AptBusy.tryParse(env({'free': false, 'busy': [{'pid': 1, 'kind': 'panel'}]}))!;
    expect(p.free, isTrue);
    expect(p.others, isEmpty);
    expect(AptBusy.tryParse(env({'busy': [{'pid': 1, 'kind': 'waiting', 'tty': 'pts/0'}]}))!.headline, 'Another program is using apt');
  });

  test('odd values are left out, never invented', () {
    expect(AptBusy.tryParse(env({'free': true})), isNull);
    expect(AptBusy.tryParse({'ok': false}), isNull);
    final b = AptBusy.tryParse(env({'busy': [
      {'pid': '8', 'kind': 'busy'},
      {'pid': 9, 'kind': 'exploding'},
      'row',
      {'pid': 10, 'kind': 'busy', 'program': 'p' * 99, 'seconds': -4, 'locks': ['dpkg', '/etc/shadow', 3], 'stopped': 'yes', 'started_by': 7},
    ]}))!;
    expect(b.busy.length, 1);
    final x = b.busy.first;
    expect(x.program.length, 32);
    expect(x.seconds, isNull);
    expect(x.locks, ['dpkg']);
    expect(x.stopped, isFalse);
    expect(x.startedBy, '');
    expect(x.detail, 'process 10, holds the dpkg lock');
  });

  test('ages', () {
    expect(aptAge(null), '');
    expect(aptAge(45), 'for 45 s');
    expect(aptAge(600), 'for 10 min');
    expect(aptAge(7300), 'for 2 h 1 min');
  });

  test('the apt alerts (panel 6.58.0)', () {
    expect(isAptEvent('apt_held'), isTrue);
    expect(isAptEvent('apt_free'), isTrue);
    expect(isAptEvent('apt'), isFalse);
    expect(isAptEvent('disk_health'), isFalse);
  });

  test('at most 16 rows', () {
    final b = AptBusy.tryParse(env({'busy': [for (var i = 0; i < 30; i++) {'pid': i, 'kind': 'busy'}]}))!;
    expect(b.busy.length, 16);
  });
}
