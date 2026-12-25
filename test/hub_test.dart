import 'dart:convert';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/api.dart';
import 'package:adminpanel_mobile/hub.dart';
import 'package:adminpanel_mobile/hub_page.dart';
import 'package:adminpanel_mobile/safety.dart';
import 'package:adminpanel_mobile/store.dart';
import 'package:adminpanel_mobile/templates.dart';
import 'package:adminpanel_mobile/templates_page.dart';
import 'package:adminpanel_mobile/ui.dart';
import 'safety_test.dart' show MemKv, FakeAuth;

/// 0.76.21 (panel 7.9.105): the app store's Docker Hub on the phone. The fixtures are the panel's own answers
/// (tests/test_mobile_hub.py).
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];
Map<String, Object?> env(Map<String, Object?> d) => {'ok': true, 'data': d};

void main() {
  final browse = HubBrowse.tryParse(body('hub_browse_79105'))!;
  final tags = HubTags.tryParse(body('hub_tags_79105'))!;
  final info = HubImageInfo.tryParse(body('hub_image_79105'))!;

  test('browse: Docker and other publishers (a real answer)', () {
    expect(browse.results.map((x) => x.name), ['nginx', 'grafana/grafana']);
    final n = browse.results.first;
    expect(n.official, isTrue);
    expect(n.by, 'Docker Official Image');
    expect(n.image, 'docker.io/library/nginx');
    expect(n.icon, 'nginx');
    expect(n.page, 'https://hub.docker.com/_/nginx');
    expect(browse.results[1].by, 'by grafana');
    expect(browse.publishers, [('Docker', 1), ('grafana', 1)]);
    expect(browse.pick(official: true).map((x) => x.name), ['nginx']);
    expect(browse.pick(official: false).map((x) => x.name), ['grafana/grafana']);
    expect(browse.pick(category: 'Monitoring & observability').map((x) => x.name), ['grafana/grafana']);
    expect(browse.pick(publisher: 'Docker').map((x) => x.name), ['nginx']);
  });

  test('search (a real answer)', () {
    final s = HubSearch.tryParse(body('hub_search_79105'))!;
    expect(s.results.map((x) => x.name), ['nginx', 'jc21/nginx-proxy-manager']);
    expect(s.results[1].official, isFalse);
  });

  test('versions: which this server can run, and which Get offers (a real answer)', () {
    expect(tags.repo, 'nginx');
    expect(tags.arch, 'amd64');
    expect(tags.tags.map((t) => t.name), ['latest', '1.29.4-alpine', 'arm-only']);
    expect(tags.tags.first.image, 'docker.io/library/nginx:latest');
    expect(tags.tags.last.here, isFalse);
    expect(tags.best!.name, 'latest');
    expect(tags.more, isTrue);
  });

  test('what the downloaded image declares (a real answer)', () {
    expect(info.downloaded, isTrue);
    expect(info.name, 'nginx-2');
    expect(info.ports.map((p) => '${p.container}/${p.proto}'), ['80/tcp', '443/tcp', '8443/udp']);
    expect(info.volumes.map((v) => '${v.target}=${v.folder}'), ['/var/cache/nginx=nginx', '/etc/nginx/conf.d=conf.d']);
    expect(info.vpn, isTrue);
  });

  test('odd values are left out, never invented', () {
    final b = HubBrowse.tryParse(env({'results': [
      {'name': 'Bad Name', 'pulls': 1}, {'name': '../x'}, {'name': 'ok/app', 'official': true, 'pulls': -5, 'page': 'https://evil.example/', 'icon': 'Bad Icon'},
    ]}))!;
    expect(b.results.map((x) => x.name), ['ok/app']);
    final x = b.results.single;
    expect(x.official, isFalse); // a name with a publisher is never Docker's own
    expect(x.pulls, 0);
    expect(x.page, '');
    expect(x.icon, isNull);
    final t = HubTags.tryParse(env({'repo': 'nginx', 'tags': [
      {'name': 'ok', 'image': 'docker.io/library/nginx:ok'}, {'name': 'x', 'image': 'ghcr.io/x:x'}, {'name': '-bad', 'image': 'docker.io/library/nginx:-bad'},
      {'name': 'other', 'image': 'docker.io/library/nginx:not-other'},
    ]}))!;
    expect(t.tags.map((g) => g.name), ['ok']);
    expect(HubImageInfo.tryParse(env({'image': 'nginx:latest'})), isNull);
    expect(HubTags.tryParse(env({'repo': 'Bad', 'tags': []})), isNull);
  });

  test('numbers in short', () {
    expect(hubCount(12000000000), '12B');
    expect(hubCount(3200), '3.2K');
    expect(hubCount(150000000), '150M');
    expect(hubCount(900), '900');
    expect(hubSize(72000000), '72 MB');
    expect(hubSize(0), '');
    final now = DateTime.utc(2026, 12, 25, 12);
    expect(hubAgo('2026-12-25T10:00:00Z', now), '2h');
    expect(hubAgo('2026-12-20T12:00:00Z', now), '5d');
    expect(hubAgo('', now), '');
  });

  // the widgets get the same images without a logo: a logo would be asked of the (absent) panel
  final plain = HubBrowse(categories: browse.categories, publishers: browse.publishers, results: [
    for (final x in browse.results) HubItem(name: x.name, image: x.image, publisher: x.publisher, description: x.description, updated: x.updated,
        page: x.page, official: x.official, stars: x.stars, pulls: x.pulls, categories: x.categories),
  ]);
  final s = Safety(PairingStore(kv: MemKv()), auth: FakeAuth());
  final g = Guard(safety: s, serverName: 'Web', hostname: 'web-01', fresh: () async => null);
  Widget app(Widget home) => MaterialApp(theme: buildTheme(AppColors.light, Brightness.light), home: home);

  testWidgets('the Docker Hub tab: sections, filters, Get', (t) async {
    t.view.physicalSize = const Size(1200, 2600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final c = PanelClient('192.0.2.1:8443', 'AA');
    await t.pumpWidget(app(Scaffold(body: ListView(children: [
      HubView(client: c, serverName: 'Web', canActContainers: true, guard: g, onRevoked: () async {}, initial: plain),
    ]))));
    expect(find.text('Most pulled images'), findsOneWidget);
    expect(find.text('nginx'), findsOneWidget);
    expect(find.text('grafana/grafana'), findsOneWidget);
    expect(find.text('Docker Official Image'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Get'), findsNWidgets(2));
    await t.tap(find.widgetWithText(ChoiceChip, 'Other publishers'));
    await t.pump();
    expect(find.text('Popular apps from other publishers'), findsOneWidget);
    expect(find.text('nginx'), findsNothing);
    expect(find.text('grafana/grafana'), findsOneWidget);
    expect(t.takeException(), isNull);
    c.close();
  });

  testWidgets("an image's page: Get latest, and a version this server cannot run", (t) async {
    t.view.physicalSize = const Size(1200, 2600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final c = PanelClient('192.0.2.1:8443', 'AA');
    await t.pumpWidget(app(HubImagePage(client: c, serverName: 'Web', item: plain.results.first, canActContainers: true, guard: g, onRevoked: () async {}, initial: tags)));
    expect(find.text('Get latest'), findsOneWidget);
    expect(find.text('Versions'), findsWidgets); // the section, and the count's label
    expect(find.text('1.29.4-alpine'), findsOneWidget);
    expect(find.textContaining('Not built for this server (amd64)'), findsOneWidget);
    expect(find.text('More versions'), findsOneWidget);
    expect(find.textContaining('Not an official image'), findsNothing);
    expect(t.takeException(), isNull);
    c.close();
  });

  testWidgets('the start form, filled from what the image declares', (t) async {
    t.view.physicalSize = const Size(1200, 3000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final c = PanelClient('192.0.2.1:8443', 'AA');
    await t.pumpWidget(app(HubRunPage(client: c, serverName: 'Web', item: plain.results.first, tag: tags.tags[1], canActContainers: true, guard: g,
        onRevoked: () async {}, initial: info)));
    expect(find.text('nginx:1.29.4-alpine'), findsOneWidget);
    expect(find.text('nginx-2'), findsOneWidget);
    expect(find.text('→ 80/tcp'), findsOneWidget);
    expect(find.text('→ 8443/udp'), findsOneWidget);
    expect(find.text('VPN only'), findsWidgets); // the TCP ports go on the VPN when it is set up
    expect(find.textContaining('Kept in /srv/apps/nginx-2/conf.d'), findsOneWidget);
    await t.tap(find.text('/var/cache/nginx'));
    await t.pump();
    expect(find.textContaining('Not kept: lost when the container is removed'), findsOneWidget);
    await t.tap(find.text('Add a variable'));
    await t.pump();
    expect(find.widgetWithText(TextField, 'Value'), findsOneWidget);
    expect(find.text('Start'), findsOneWidget);
    expect(t.takeException(), isNull);
    c.close();
  });

  testWidgets('before the download: a Download button, no form', (t) async {
    final c = PanelClient('192.0.2.1:8443', 'AA');
    await t.pumpWidget(app(HubRunPage(client: c, serverName: 'Web', item: plain.results[1], tag: tags.tags.first, canActContainers: true, guard: g,
        onRevoked: () async {}, initial: HubImageInfo.tryParse(env({'image': 'docker.io/grafana/grafana:latest', 'downloaded': false, 'name': 'grafana'}))!)));
    expect(find.text('Download it'), findsOneWidget);
    expect(find.text('Start'), findsNothing);
    expect(find.text('by grafana'), findsOneWidget);
    expect(t.takeException(), isNull);
    c.close();
  });

  testWidgets('the store: Templates and Docker Hub tabs when the panel has it', (t) async {
    final c = PanelClient('192.0.2.1:8443', 'AA');
    await t.pumpWidget(app(TemplatesPage(client: c, serverName: 'Web', canActContainers: true, guard: g, onRevoked: () async {}, hub: true,
        initial: const TemplateList(templates: [TemplateRow(id: 'jellyfin', title: 'Jellyfin', category: 'Media', about: 'Your films')]))));
    expect(find.text('App store'), findsOneWidget);
    expect(find.text('Templates'), findsOneWidget);
    expect(find.text('Docker Hub'), findsOneWidget);
    expect(find.text('Jellyfin'), findsOneWidget);
    await t.pumpWidget(app(TemplatesPage(client: c, serverName: 'Web', canActContainers: true, guard: g, onRevoked: () async {},
        initial: const TemplateList(templates: [TemplateRow(id: 'jellyfin', title: 'Jellyfin', category: 'Media')]))));
    expect(find.text('App templates'), findsOneWidget);
    expect(find.text('Docker Hub'), findsNothing);
    expect(t.takeException(), isNull);
    c.close();
  });
}
