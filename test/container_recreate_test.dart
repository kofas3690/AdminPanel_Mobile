import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/containers.dart';
import 'package:adminpanel_mobile/models.dart';

/// Recreate on the phone (panel 7.9.28, app 0.59.0): real answers from the panel's own code.
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];

void main() {
  test('started: the job to follow', () {
    final j = recreateStarted(body('container_recreate_started_7928'));
    expect(j, isNotNull);
    expect(j!.length, 16);
    expect(recreateStarted({'ok': true, 'data': {'job': '../etc'}}), isNull);
    expect(recreateStarted({'ok': false}), isNull);
  });

  test('done: the new id, so the screen shows the new container', () {
    final j = RecreateJob.tryParse(body('container_recreate_done_7928'))!;
    expect(j.ok, isTrue);
    expect(j.running, isFalse);
    expect(j.title, 'Recreate jellyfin');
    expect(j.newId, 'd' * 64);
    expect(j.unchanged, isFalse);
    expect(j.lines, contains('Starting the new container...'));
  });

  test('no newer image: unchanged, the same id', () {
    final j = RecreateJob.tryParse(body('container_recreate_unchanged_7928'))!;
    expect(j.ok, isTrue);
    expect(j.unchanged, isTrue);
    expect(j.newId, 'b' * 64);
  });

  test('refused by the server: failed, with its reason, and no new id', () {
    final j = RecreateJob.tryParse(body('container_recreate_failed_7928'))!;
    expect(j.ok, isFalse);
    expect(j.running, isFalse);
    expect(j.error, contains('log options'));
    expect(j.newId, '');
  });

  test('a Compose container: the panel says to update its stack', () {
    final b = body('container_recreate_compose_7928') as Map;
    expect(recreateStarted(b), isNull);
    expect((b['error'] as Map)['message'], contains('update the stack'));
  });

  test('odd answers are refused or emptied, never guessed', () {
    expect(RecreateJob.tryParse({'ok': true, 'data': {'id': 'zz', 'status': 'done'}}), isNull);
    expect(RecreateJob.tryParse({'ok': true, 'data': {'id': '0123456789abcdef', 'status': 'maybe'}}), isNull);
    final j = RecreateJob.tryParse({'ok': true, 'data': {'id': '0123456789abcdef', 'status': 'done', 'result': {'id': 'not-an-id', 'unchanged': 'yes'}, 'lines': [1, 'a']}})!;
    expect(j.newId, '');
    expect(j.unchanged, isFalse);
    expect(j.lines, ['a']);
  });

  test('capabilities: an administrator on a full phone may; an older panel says nothing', () {
    final c = Capabilities.tryParse(body('capabilities_container_recreate_7928'))!;
    expect(c.containerRecreate, isTrue);
    expect(c.feature('container_recreate'), isTrue);
    final old = Capabilities.tryParse(body('capabilities_container_schedule_7927'))!;
    expect(old.containerRecreate, isFalse);
    expect(old.feature('container_recreate'), isFalse);
  });

  test('the hint says where to go', () {
    expect(updateHint('update'), contains('on the web panel'));
    expect(updateHint('update', canRecreate: true), 'Its registry has a newer version of its image. Recreate it below to get it.');
    expect(updateHint('downloaded', canRecreate: true), contains('Recreate it below.'));
    expect(updateHint('update', project: 'wiki', canRecreate: true), contains('Update its stack (wiki) on the Stacks screen'));
  });
}
