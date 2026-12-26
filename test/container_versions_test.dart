import 'dart:convert';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/containers.dart';
import 'package:adminpanel_mobile/ui.dart';
import 'package:adminpanel_mobile/versions.dart';
import 'package:adminpanel_mobile/versions_view.dart';

/// 0.76.23 (panel 7.9.107): newer versions of a container's image, and Change version. The fixtures are the panel's own
/// answers (tests/test_container_versions.py).
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];
Map<String, Object?> env(Map<String, Object?> d) => {'ok': true, 'data': d};

void main() {
  final all = ContainerVersions.tryParse(body('container_versions_79107'))!;
  final web = all.containers.firstWhere((x) => x.name == 'web');

  test('the versions (a real answer)', () {
    expect(all.containers.map((x) => x.name).toSet(), {'web', 'jellyfin', 'db'});
    expect(all.arch, 'amd64');
    expect(web.tag, '1.29.3');
    expect(web.repo, 'nginx'); // library/ is left out
    expect(web.newer.map((n) => '${n.kind}:${n.tag}'), ['fix:1.29.4', 'minor:1.30.0', 'major:2.0.1']);
    expect(web.first!.tag, '1.29.4');
    expect(all.containers.firstWhere((x) => x.name == 'db').stack, 'blog');
    expect(all.of(web.id), same(web));
    expect(all.of('0' * 64), isNull);
  });

  test('the job of a version change is the Recreate job (a real answer)', () {
    final j = RecreateJob.tryParse(body('container_version_job_79107'))!;
    expect(j.ok, isTrue);
    expect(j.newId, 'b' * 64);
  });

  test('odd values are left out, never invented', () {
    final v = ContainerVersions.tryParse(env({'containers': [
      {'id': 'bad', 'tag': '1.0'},
      {'id': 'a' * 64, 'tag': '1.0', 'fix': {'tag': '1.0'}, 'minor': {'tag': 'x y'}, 'major': {'tag': '2.0', 'updated': 5}},
    ]}))!;
    expect(v.containers.length, 1);
    expect(v.containers.single.newer.map((n) => n.tag), ['2.0']); // not the same tag, not a bad one
    expect(v.containers.single.newer.single.updated, '');
    expect(ContainerVersions.tryParse(env({'containers': 'x'})), isNull);
    expect(versionTagRe.hasMatch('1.29.4-alpine'), isTrue);
    expect(versionTagRe.hasMatch('-x'), isFalse);
  });

  Widget app(Widget w) => MaterialApp(theme: buildTheme(AppColors.light, Brightness.light), home: Scaffold(body: ListView(children: [w])));

  testWidgets('the card: each version, its kind, and Change to', (t) async {
    t.view.physicalSize = const Size(1200, 2000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    NewerVersion? asked;
    await t.pumpWidget(app(NewerVersionsCard(v: web, enabled: true, onChange: (n) => asked = n)));
    expect(find.textContaining('It runs 1.29.3'), findsOneWidget);
    expect(find.text('A fix of the same version, 2026-11-20'), findsOneWidget);
    expect(find.textContaining('A new major version'), findsOneWidget);
    expect(find.text('Change to 1.30.0'), findsOneWidget);
    await t.tap(find.text('Change to 1.30.0'));
    expect(asked?.tag, '1.30.0');
    expect(t.takeException(), isNull);
  });

  testWidgets('while one changes, none can be pressed; a stack says where instead', (t) async {
    await t.pumpWidget(app(NewerVersionsCard(v: web, enabled: false, busyTag: '1.29.4', onChange: (_) => fail('pressed'))));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await t.tap(find.text('Change to 2.0.1'));
    final db = all.containers.firstWhere((x) => x.name == 'db');
    await t.pumpWidget(app(NewerVersionsCard(v: db, enabled: true, onChange: (_) => fail('pressed'))));
    expect(find.textContaining('Change to'), findsNothing);
    expect(find.textContaining('belongs to the stack blog'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
