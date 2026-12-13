import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/containers.dart';
import 'package:adminpanel_mobile/models.dart';

/// Docker containers on the phone (panel 6.79.0, app 0.49.0): real answers from the panel's own code, and odd values.
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];
Map<String, dynamic> env(Map<String, dynamic> data) => {'ok': true, 'data': data};
final a64 = 'a' * 64;

void main() {
  test('the list: running first, logos, no stats unless asked', () {
    final l = ContainerList.tryParse(body('containers_list_679'))!;
    expect(l.installed && l.running, isTrue);
    expect(l.containers.map((c) => c.name), ['jellyfin', 'wiki-db-1']);
    expect(l.headline, '1 running, 1 stopped');
    final jf = l.containers.first;
    expect(jf.icon, 'jellyfin');
    expect(jf.word, 'Running');
    expect(jf.tone, 'ok');
    expect(jf.portWords, '8096 → 8096/tcp');
    expect(jf.useWords, isNull);
    final db = l.containers[1];
    expect(db.word, 'Stopped');
    expect(db.tone, 'bad');
    expect(db.project, 'wiki');
    expect(l.filter('wiki').map((c) => c.name), ['wiki-db-1']);
    expect(l.filter('', stoppedOnly: true).map((c) => c.name), ['wiki-db-1']);
    expect(l.filter('JELLY').length, 1);
  });

  test('the list with live use', () {
    final l = ContainerList.tryParse(body('containers_list_stats_679'))!;
    expect(l.containers.first.cpu, 12.5);
    expect(l.containers.first.useWords, '12.5% CPU · 640MiB');
    expect(l.containers[1].useWords, isNull); // stopped
  });

  test('Docker stopped or missing is an answer, not an error', () {
    final s = ContainerList.tryParse(body('containers_not_running_679'))!;
    expect(s.running, isFalse);
    expect(s.headline, contains('not running'));
    final m = ContainerList.tryParse(body('containers_not_installed_679'))!;
    expect(m.installed, isFalse);
    expect(m.headline, 'Docker is not installed on this server');
  });

  test('one container: names of variables only', () {
    final d = ContainerDetail.tryParse(body('container_detail_679'))!;
    expect(d.name, 'jellyfin');
    expect(d.running, isTrue);
    expect(d.icon, 'jellyfin');
    expect(d.envNames, ['TZ', 'DB_PASSWORD', 'SMTP_URL']);
    expect(d.portWords, ['8096 → 8096/tcp']);
    expect(d.mounts.single.from, '/srv/jf/config');
    expect(d.mounts.single.destination, '/config');
    expect(d.networks.single.ip, '172.17.0.2');
    expect(d.health, 'healthy');
    expect(d.exitWords, isNull); // it runs
    expect(d.limitWords, 'none');
    expect(d.labels, 2);
  });

  test('exit codes and limits in words', () {
    ContainerDetail one(Map<String, dynamic> st, {Map<String, dynamic> more = const {}}) =>
        ContainerDetail.tryParse(env({'id': a64, 'state': st, ...more}))!;
    expect(one({'status': 'exited', 'exit_code': 0}).exitWords, '0 (ended normally)');
    expect(one({'status': 'exited', 'exit_code': 137, 'oom_killed': true}).exitWords, '137 (killed: out of memory)');
    expect(one({'status': 'exited', 'exit_code': 1}).exitWords, '1 (an error)');
    expect(one({'status': 'running'}, more: {'cpus': 1.5, 'memory_limit': 2147483648}).limitWords, '1.5 CPUs, 2.0 GB memory');
    expect(one({'status': 'running'}, more: {'cpus': 2}).limitWords, '2 CPUs');
  });

  test('the log, and following it', () {
    final l = ContainerLog.tryParse(body('container_logs_679'))!;
    expect(l.lines.length, 2);
    expect(l.lines.first.text, '[INF] Jellyfin started');
    expect(l.lines.first.at, isNotNull);
    expect(l.now, greaterThan(0));
    expect(nextSince(l.now), l.now - 1);
    final again = [LogLine.parse('2026-12-02T10:00:05.200000000Z [WRN] Slow request'), LogLine.parse('2026-12-02T10:00:09.000000000Z new')];
    expect(newerLines(l.lines, again).map((x) => x.text), ['new']); // the line already shown is not added twice
    expect(newerLines(const [], again).length, 2);
    expect(LogLine.parse('no time here').time, '');
  });

  test('after an action', () {
    final r = ContainerActed.tryParse(body('container_action_stop_679'))!;
    expect(r.action, 'stop');
    expect(r.container!.state, 'exited');
    expect(ContainerActed.tryParse(env({'action': 'remove'})), isNull);
  });

  test('a logo is only a small PNG', () {
    final png = logoPng(body('container_logo_679'));
    expect(png, isNotNull);
    expect(png!.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
    expect(logoPng(env({'name': 'x', 'logo': null})), isNull);
    expect(logoPng(env({'logo': {'type': 'image/svg+xml', 'data': base64Encode(utf8.encode('<svg/>'))}})), isNull);
    expect(logoPng(env({'logo': {'type': 'image/png', 'data': base64Encode(utf8.encode('<script>'))}})), isNull);
    expect(logoPng(env({'logo': {'type': 'image/png', 'data': 'not base64!'}})), isNull);
  });

  test('odd values are left out, never invented', () {
    expect(ContainerList.tryParse(env({'containers': []})), isNull);
    expect(ContainerList.tryParse({'ok': false}), isNull);
    final l = ContainerList.tryParse(env({'installed': true, 'running': true, 'containers': [
      {'id': '../etc', 'name': 'bad'},
      {'id': a64, 'name': 'x', 'state': 'melted', 'health': 'great', 'icon': '../../x', 'cpu': '5'},
    ]}))!;
    expect(l.containers.length, 1);
    final r = l.containers.single;
    expect(r.state, '');
    expect(r.word, 'Unknown');
    expect(r.health, '');
    expect(r.icon, isNull);
    expect(r.cpu, isNull);
    expect(ContainerDetail.tryParse(env({'id': 'short'})), isNull);
  });

  test('0.50.0: a newer image and the VPN address in the list (panel 6.82.0)', () {
    final l = ContainerList.tryParse(body('containers_list_682'))!;
    final b = l.containers.firstWhere((c) => c.name == 'blender');
    final w = l.containers.firstWhere((c) => c.name == 'web');
    expect(b.vpn, ['10.77.0.130:3001']);
    expect(w.vpn, isEmpty);
    expect(b.update, 'update');
    expect(b.hasUpdate, isTrue);
    expect(b.updateWord, 'Update available');
    expect(w.hasUpdate, isFalse); // current
    expect(l.countUpdates, 1);
    expect(l.headline, endsWith(', 1 with an update'));
    expect(l.filter('', updatesOnly: true).map((c) => c.name), ['blender']);
  });

  test('0.50.0: the details: each port on the VPN, and the update', () {
    final d = ContainerDetail.tryParse(body('container_detail_682'))!;
    expect(d.ports.first.vpn, '10.77.0.130:3001');
    expect(d.ports.first.words, '10.77.0.130:3001 (VPN only) → 3001/tcp');
    expect(d.ports[1].vpn, isNull);
    expect(d.update!.status, 'update');
    expect(d.update!.waiting, isTrue);
    expect(d.update!.ref, 'linuxserver/blender:latest');
    expect(updateHint('downloaded'), contains('downloaded already'));
    expect(updateHint('update', project: 'wiki'), contains('Update its stack'));
  });

  test('0.50.0: odd values are left out', () {
    final r = ContainerRow.tryParse({'id': a64, 'update': 'soon', 'vpn': ['10.77.0.130:3001', 'evil.example:1', 7, '1.2.3.4']})!;
    expect(r.update, '');
    expect(r.vpn, ['10.77.0.130:3001']);
    final d = ContainerDetail.tryParse(env({'id': a64, 'update': {'status': 'maybe'}, 'ports': [{'container': '80/tcp', 'host_ip': '127.0.0.1', 'host_port': '80', 'vpn': 'x'}]}))!;
    expect(d.update, isNull);
    expect(d.ports.single.vpn, isNull);
    expect(d.ports.single.words, 'this server only, 80 → 80/tcp');
    expect(ContainerRow.tryParse({'id': a64})!.update, ''); // a panel before 6.80.0
  });

  test('0.50.0: the alert opens the Containers screen', () {
    expect(isImageUpdateEvent('image_update'), isTrue);
    expect(File('lib/notifications_page.dart').readAsStringSync(), contains('isImageUpdateEvent(t) => Icons.upgrade_rounded'));
    expect(File('lib/dashboard_page.dart').readAsStringSync().replaceAll('\r\n', '\n'), contains("case 'containers': // panel 6.80.0"));
  });

  test('the capability, the feature and the screen', () {
    final c = Capabilities.tryParse(env({'api_version': 1, 'capabilities': {'view': true, 'container_actions': true}, 'features': {'containers': true}}))!;
    expect(c.containerActions, isTrue);
    expect(c.feature('containers'), isTrue);
    expect(Capabilities.tryParse(env({'api_version': 1, 'capabilities': {'view': true}}))!.containerActions, isFalse);
    final dash = File('lib/dashboard_page.dart').readAsStringSync();
    expect(dash, contains("caps?.feature('containers') ?? false) && (caps?.view ?? false)"));
    expect(dash, contains('canAct: caps?.containerActions ?? false'));
    final page = File('lib/containers_page.dart').readAsStringSync();
    expect(page, contains('needs: (c) => c.containerActions'));
    expect(page, isNot(contains("'remove'")));
  });

  // Open buttons (panel 7.9.25, app 0.57.0): "open" in the list and the details, from the panel's own code
  test('open: a port on all addresses opens at the panel\'s own address, a VPN port at the VPN address', () {
    final l = ContainerList.tryParse(body('containers_list_7925'))!;
    final by = {for (final c in l.containers) c.name: c};
    final b = by['blender']!.open;
    expect(b.length, 1);
    expect(b.first.label, 'Open 3001');
    expect(b.first.uri('192.168.109.132:8443').toString(), 'http://192.168.109.132:3001/');
    expect(b.first.uri('panel.example.org:8443').toString(), 'http://panel.example.org:3001/');
    final cs = by['code-server']!.open;
    expect(cs.single.label, 'Open 8444 (VPN)');
    expect(cs.single.uri('192.168.109.132:8443').toString(), 'http://10.77.0.133:8444/');
    expect(by['nightly']!.open, isEmpty);
  });
  test('open: odd values are left out, IPv6 gets brackets, an older panel gives none', () {
    expect(OpenLink.parse([
      {'port': 'x', 'host': '', 'scheme': 'http'},
      {'port': 70000, 'host': '', 'scheme': 'http'},
      {'port': 80, 'host': 'evil.example/', 'scheme': 'http'},
      {'port': 80, 'host': '', 'scheme': 'javascript'},
      'nope',
    ]), isEmpty);
    expect(const OpenLink(8080, 'fd00::1', 'http', false).uri('x:1').toString(), 'http://[fd00::1]:8080/');
    expect(OpenLink.parse(null), isEmpty);
    final d = ContainerDetail.tryParse(env({'id': a64, 'name': 'web', 'open': [{'port': 8443, 'host': '', 'scheme': 'https', 'vpn': false}]}))!;
    expect(d.open.single.uri('10.0.0.5:8443').toString(), 'https://10.0.0.5:8443/');
    expect(ContainerDetail.tryParse(env({'id': a64}))!.open, isEmpty);
  });
}
