import 'dart:convert';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/api.dart';
import 'package:adminpanel_mobile/installed.dart';
import 'package:adminpanel_mobile/installed_view.dart';
import 'package:adminpanel_mobile/safety.dart';
import 'package:adminpanel_mobile/store.dart';
import 'package:adminpanel_mobile/templates.dart';
import 'package:adminpanel_mobile/templates_page.dart';
import 'package:adminpanel_mobile/ui.dart';
import 'safety_test.dart' show MemKv, FakeAuth;

/// 0.76.24 (panel 7.9.108): the app store's Installed tab. The fixture is the panel's own answer (tests/test_store_installed.py).
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];
Map<String, Object?> env(Map<String, Object?> d) => {'ok': true, 'data': d};

void main() {
  final all = InstalledApps.tryParse(body('store_installed_79108'))!;
  InstalledApp named(String n) => all.apps.firstWhere((a) => a.name == n);

  test('what is installed (a real answer)', () {
    expect(all.running, isTrue);
    expect(all.apps.length, 5);
    expect(named('jellyfin').title, 'Jellyfin');
    expect(named('jellyfin').from, 'Panel template');
    expect(named('jellyfin').update, 'update');
    expect(named('jellyfin').open.single.port, 8096);
    expect(named('sonarr').from, 'LinuxServer.io');
    expect(named('web').from, 'Docker Hub');
    expect(named('web').newest, '11.2.1');
    expect(named('web').open.single.scheme, 'https');
    expect(named('app').from, 'Image');
    expect(named('app').running, isFalse);
    expect(named('app').stateWords, 'Stopped');
    expect(named('blog-db-1').stack, 'blog');
    expect(all.runningCount, 4);
    expect(all.updates, 2);
    expect(all.groups, ['', 'blog']);
  });

  test('search and show', () {
    expect(all.filter('jelly').map((a) => a.name), ['jellyfin']);
    expect(all.filter('', show: 'stopped').map((a) => a.name), ['app']);
    expect(all.filter('', show: 'updates').map((a) => a.name).toSet(), {'web', 'jellyfin'});
    expect(all.filter('blog').map((a) => a.name), ['blog-db-1']);
  });

  test('odd values are left out, never invented', () {
    final x = InstalledApps.tryParse(env({'running': true, 'apps': [
      {'id': 'bad'},
      {'id': 'a' * 64, 'name': 'x', 'image': 'x:1', 'source': 'evil', 'newer': {'fix': {'tag': 5}}, 'open': [{'port': 99999, 'host': '', 'scheme': 'http'}]},
    ]}))!;
    expect(x.apps.length, 1);
    expect(x.apps.single.source, 'other');
    expect(x.apps.single.newest, '');
    expect(x.apps.single.open, isEmpty);
    expect(x.apps.single.title, 'x');
    expect(InstalledApps.tryParse(env({'nothing': 1})), isNull);
    final off = InstalledApps.tryParse(env({'running': false, 'error': 'Docker is not running', 'apps': []}))!;
    expect(off.running, isFalse);
  });

  final s = Safety(PairingStore(kv: MemKv()), auth: FakeAuth());
  final g = Guard(safety: s, serverName: 'Web', hostname: 'web-01', fresh: () async => null);
  Widget app(Widget home) => MaterialApp(theme: buildTheme(AppColors.light, Brightness.light), home: home);

  testWidgets('the Installed list: grouped, with state, a new version and Open', (t) async {
    final c = PanelClient('192.0.2.1:8443', 'AA');
    String? opened;
    await t.pumpWidget(app(Scaffold(body: ListView(children: [
      InstalledView(client: c, initial: all, logos: false, onRevoked: () async {}, openContainer: (id) => opened = id),
    ]))));
    expect(find.text('Apps'), findsOneWidget);
    expect(find.text('Stack: blog'), findsOneWidget);
    expect(find.text('Jellyfin'), findsOneWidget);
    expect(find.text('New version 11.2.1'), findsOneWidget);
    expect(find.text('Update available'), findsOneWidget);
    expect(find.text('Open 8096'), findsOneWidget);
    expect(find.text('Stopped'), findsOneWidget);
    await t.tap(find.text('Jellyfin'));
    expect(opened, 'a' * 64);
    await t.tap(find.text('Stopped 1'));
    await t.pump();
    expect(find.text('Jellyfin'), findsNothing);
    expect(find.text('ghcr.io/me/app'), findsOneWidget);
    expect(t.takeException(), isNull);
    c.close();
  });

  testWidgets('the store has an Installed tab when the panel has it', (t) async {
    final c = PanelClient('192.0.2.1:8443', 'AA');
    const tl = TemplateList(templates: [TemplateRow(id: 'jellyfin', title: 'Jellyfin', category: 'Media', about: 'Your films')]);
    await t.pumpWidget(app(TemplatesPage(client: c, serverName: 'Web', canActContainers: true, guard: g, onRevoked: () async {}, hub: true,
        initial: tl, initialInstalled: all, openContainer: (ctx, id) {})));
    expect(find.text('Installed'), findsOneWidget);
    await t.tap(find.text('Installed'));
    await t.pump();
    expect(find.text('Stack: blog'), findsOneWidget);
    await t.pumpWidget(app(TemplatesPage(client: c, serverName: 'Web', canActContainers: true, guard: g, onRevoked: () async {}, hub: true, initial: tl)));
    expect(find.text('Installed'), findsNothing);
    expect(t.takeException(), isNull);
    c.close();
  });
}
