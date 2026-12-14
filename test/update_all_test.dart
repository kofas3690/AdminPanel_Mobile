import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/containers.dart';
import 'package:adminpanel_mobile/models.dart';

/// Update all on the phone (panel 7.9.33, app 0.61.0): real answers from the panel's own code.
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];

void main() {
  test('before any run: nothing to show', () {
    final p = UpdateAllProgress.tryParse(body('container_update_all_none_7933'))!;
    expect(p.on, isFalse);
    expect(p.ran, isFalse);
    expect(p.headline, '');
  });

  test('started: what it will update', () {
    final p = UpdateAllProgress.tryParse(body('container_update_all_started_7933'))!;
    expect(p.on, isTrue);
    expect(p.all, isTrue);
    expect(p.containers, ['jellyfin', 'old', 'web']);
    expect(p.stacks, ['blender']);
  });

  test('running: which one now, of how many, and what is skipped', () {
    final p = UpdateAllProgress.tryParse(body('container_update_all_running_7933'))!;
    expect(p.on, isTrue);
    expect(p.total, 3);
    expect(p.headline, 'Updating 1 of 3: jellyfin');
    expect(p.skipped.single.$1, 'old');
    expect(p.skipped.single.$2, contains('not running'));
  });

  test('ended: each result, one rolled back with why', () {
    final p = UpdateAllProgress.tryParse(body('container_update_all_done_7933'))!;
    expect(p.on, isFalse);
    expect(p.done.map((r) => r.name), ['jellyfin', 'web', 'blender']);
    expect(p.done.map((r) => r.words), ['Updated', 'Rolled back', 'Updated']);
    expect(p.done[1].tone, 'warn');
    expect(p.done[1].why, contains('stopped 12 seconds'));
    expect(p.done[2].kind, 'stack');
    expect(p.updated, 2);
    expect(p.rolledBack, 1);
    expect(p.headline, 'Update all ended: 2 updated, 1 rolled back, 1 skipped.');
  });

  test('the daily run is named as such; checking the registries is said', () {
    expect(const UpdateAllProgress(started: 5, ended: 9, done: [UpdateResult('container', 'a', ok: true)]).headline,
        'The automatic update ended: 1 updated.');
    expect(const UpdateAllProgress(on: true, started: 5, current: 'checking the registries').headline, 'Checking the registries for newer images…');
    expect(const UpdateAllProgress(on: true, started: 5).headline, 'Starting…');
  });

  test('refusals come back in the panel\'s words', () {
    for (final (name, words) in [('container_update_all_nocheck_7933', 'Check now first'), ('container_update_all_nothing_7933', 'No container or stack has a newer image')]) {
      final b = body(name) as Map;
      expect(UpdateAllProgress.tryParse(b), isNull);
      expect((b['error'] as Map)['message'], contains(words));
    }
  });

  test('odd answers are left out, never guessed', () {
    final p = UpdateAllProgress.tryParse({'ok': true, 'data': {'on': false, 'started': -1, 'total': 'x',
        'done': [{'name': 'a', 'ok': 'yes'}, 'junk', {'ok': true}], 'skipped': [{'why': 'no name'}, {'name': 'b'}], 'containers': [1, '', 'c']}})!;
    expect(p.started, 0);
    expect(p.total, 0);
    expect(p.done.single.ok, isFalse);
    expect(p.skipped.single.$1, 'b');
    expect(p.containers, ['c']);
    expect(UpdateAllProgress.tryParse({'ok': true, 'data': {'started': 1}}), isNull);
  });

  test('capabilities: an administrator on a full phone may start it; an older panel has none', () {
    final c = Capabilities.tryParse(body('capabilities_container_update_all_7933'))!;
    expect(c.containerUpdateAll, isTrue);
    expect(c.feature('container_update_all'), isTrue);
    final old = Capabilities.tryParse(body('capabilities_container_runs_7930'))!;
    expect(old.containerUpdateAll, isFalse);
    expect(old.feature('container_update_all'), isFalse);
  });
}
