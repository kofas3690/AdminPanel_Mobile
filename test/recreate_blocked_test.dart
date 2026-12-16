import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/containers.dart';

/// Recreate says what blocks it before it is pressed (panel 7.9.38, app 0.64.0).
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];
Map<String, dynamic> env(Map<String, dynamic> data) => {'ok': true, 'data': data};

void main() {
  test('a real answer: devices and the host\'s processes block it', () {
    final d = ContainerDetail.tryParse(body('container_recreate_blocked_7938'))!;
    expect(d.recreateBlocked, ['devices', 'the host\'s processes']);
    expect(d.recreateBlockedWords,
        'It cannot be recreated from the panel, because it has devices; the host\'s processes. Recreate it on the command line (or with Compose) instead.');
  });

  test('an older panel (7.9.27) sends none: Recreate is offered as before', () {
    final d = ContainerDetail.tryParse(body('container_detail_sched_7927'))!;
    expect(d.recreateBlocked, isEmpty);
    expect(d.recreateBlockedWords, isEmpty);
  });

  test('odd values are left out', () {
    final id = 'a' * 64;
    expect(ContainerDetail.tryParse(env({'id': id, 'recreate_blocked': 'devices'}))!.recreateBlocked, isEmpty);
    expect(ContainerDetail.tryParse(env({'id': id, 'recreate_blocked': [7, '  ', 'devices', null]}))!.recreateBlocked, ['devices']);
    expect(ContainerDetail.tryParse(env({'id': id, 'recreate_blocked': List.filled(30, 'x' * 300)}))!.recreateBlocked.length, 10);
    expect(ContainerDetail.tryParse(env({'id': id, 'recreate_blocked': ['x' * 300]}))!.recreateBlocked.single.length, 120);
  });

  test('the newer-image note points below instead of at Recreate', () {
    expect(updateHint('update', canRecreate: true, blocked: true), 'Its registry has a newer version of its image. It has to be recreated on the command line (see below) to get it.');
    expect(updateHint('update', canRecreate: true), contains('Recreate it below'));
    expect(updateHint('update', project: 'wiki', canRecreate: true, blocked: true), contains('Update its stack (wiki)'));
  });
}
