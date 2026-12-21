import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/hangguard.dart';
import 'package:adminpanel_mobile/models.dart';

/// The Hang guard (panel 7.9.57, app 0.70.0): real answers from the panel's own code, and odd values.
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];
Map<String, dynamic> env(Map<String, dynamic> data) => {'ok': true, 'data': data};

void main() {
  test('a real answer: the last boot stopped, out of memory and a stuck processor, nothing on', () {
    final h = HangGuard.tryParse(body('hangguard_stopped_7957'))!;
    final b = h.lastBoot;
    expect(b.known, isTrue);
    expect(b.clean, isFalse);
    expect(b.stopped, isTrue);
    expect(b.title, 'The server stopped without shutting down');
    expect(b.detail, contains('ran out of memory'));
    expect(b.kinds, ['memory', 'lockup']);
    expect(b.signs.length, 10);
    expect(b.signs.every((s) => s.message.length <= 300), isTrue);
    expect(b.signs.last.kindWord, 'Processor stuck');
    expect(b.logWindow, [b.end! - 600, b.end! + 60]);
    expect(h.protections.map((p) => p.id).toList(), ['earlyoom', 'restart', 'journal']);
    expect(h.protections.any((p) => p.on), isFalse);
    expect(h.todo, ['earlyoom', 'restart', 'journal']);
    expect(h.tone, 'bad');
    expect(h.headline, 'The server stopped without shutting down');
    expect(h.memoryMb, 940);
    expect(h.small, isTrue);
    expect(h.swapMb, 0);
    expect(h.watchdogDevice, isFalse);
  });

  test('after the switches: earlyoom on, then everything', () {
    final one = HangGuard.tryParse(body('hangguard_earlyoom_on_7957'))!;
    expect(one.item('earlyoom')!.on, isTrue);
    expect(one.todo, ['restart', 'journal']);
    final all = HangGuard.tryParse(body('hangguard_all_on_7957'))!;
    expect(all.protections.every((p) => p.on), isTrue);
    expect(all.todo, isEmpty);
    expect(all.item('journal')!.note, 'Now 24.0MB on disk.');
    expect(all.tone, 'bad'); // the last boot still stopped
  });

  test('a clean shutdown: no verdict, and the headline counts the protections', () {
    final h = HangGuard.tryParse(body('hangguard_clean_7957'))!;
    expect(h.lastBoot.clean, isTrue);
    expect(h.lastBoot.stopped, isFalse);
    expect(h.lastBoot.logWindow, isNull);
    expect(h.lastBoot.signs, isEmpty);
    expect(h.item('earlyoom')!.available, isFalse);
    expect(h.item('earlyoom')!.note, contains('sudo apt install earlyoom'));
    expect(h.todo, isEmpty);
    expect(h.tone, 'ok');
    expect(h.headline, '2 of 3 protections on');
  });

  test('odd values are left out, never invented', () {
    expect(HangGuard.tryParse(env({'last_boot': {}})), isNull); // no protections: not an answer
    final h = HangGuard.tryParse(env({
      'protections': [
        {'id': 'earlyoom', 'on': true},
        {'id': 'swap', 'on': true},
        {'id': 'restart', 'on': 'yes'},
        'x',
      ],
      'todo': ['restart', 'swap', 3, 'earlyoom'],
      'last_boot': {'known': true, 'clean': false, 'title': 'The server stopped without shutting down', 'kinds': ['memory', 'aliens'],
          'signs': [{'t': 'soon', 'kind': 'memory'}, {'t': 5, 'kind': 'aliens', 'm': 'x'}]},
      'watchdog': 'yes',
      'memory_mb': '1GB',
    }))!;
    expect(h.protections.map((p) => p.id).toList(), ['earlyoom']);
    expect(h.todo, ['earlyoom']); // only ids it knows
    expect(h.lastBoot.kinds, ['memory']);
    expect(h.lastBoot.signs.length, 1);
    expect(h.lastBoot.signs.first.kindWord, 'Sign');
    expect(h.lastBoot.logWindow, isNull); // no end time: nothing to open
    expect(h.memoryMb, isNull);
    expect(h.small, isFalse);
    expect(h.watchdogDevice, isFalse);
  });

  test('the capability and the feature', () {
    final admin = Capabilities.tryParse(env({'role': 'admin', 'read_only': false, 'capabilities': {'view': true, 'hangguard_manage': true}, 'features': {'hangguard': true}}))!;
    expect(admin.hangguardManage, isTrue);
    expect(admin.feature('hangguard'), isTrue);
    final viewer = Capabilities.tryParse(env({'role': 'viewer', 'read_only': true, 'capabilities': {'view': true}, 'features': {'hangguard': true}}))!;
    expect(viewer.hangguardManage, isFalse);
  });
}
