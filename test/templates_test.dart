import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/models.dart';
import 'package:adminpanel_mobile/templates.dart';

/// App templates on the phone (panel 6.90.0, app 0.52.0): real answers from the panel's own code (*_690), and odd values.
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];
Map<String, dynamic> env(Map<String, dynamic> data) => {'ok': true, 'data': data};
String src(String path) => File(path).readAsStringSync().replaceAll('\r\n', '\n');

void main() {
  test('the list: kinds in the web page order, what can start, what can be a stack', () {
    final l = TemplateList.tryParse(body('templates_list_690'))!;
    expect(l.vpn, isTrue);
    expect(l.vpnAddress, '10.77.0.130');
    expect(l.lsioCount, 192);
    expect(l.templates.length, 210);
    expect(l.categories.first, 'Desktop apps');
    expect(l.categories, contains('App + database'));
    final by = {for (final t in l.templates) t.id: t};
    expect(by['blender']!.canRun, isTrue);
    expect(by['blender']!.inUse, ['blender']);
    expect(by['stack-wordpress']!.isStack, isTrue);
    expect(by['stack-wordpress']!.canRun, isFalse);
    expect(by['stack-wordpress']!.canStack, isTrue);
    expect(by['lsio-plex']!.canRun || by['lsio-plex']!.canStack, isFalse);
    expect(by['lsio-wireguard']!.canRun, isFalse);
    expect(by['lsio-wireguard']!.canStack, isTrue);
    expect(by['lsio-wireguard']!.source, 'linuxserver.io');
    expect(l.filter('blender').map((t) => t.id), contains('blender'));
    expect(l.filter('', category: 'App + database').every((t) => t.isStack), isTrue);
  });

  test('one template, filled in for this server', () {
    final d = TemplateDetail.tryParse(body('template_detail_690'))!;
    expect(d.row.id, 'blender');
    expect(d.name, 'blender-2');
    expect(d.image, 'lscr.io/linuxserver/blender:latest');
    expect(d.ports.map((p) => (p.host, p.container, p.ip, p.moved)), [(3002, 3000, 'vpn', true), (3001, 3001, 'vpn', false)]);
    expect(d.shmMb, 1024);
    expect(d.volumes.single.sourceFor('b3d'), '/srv/apps/b3d/config');
    expect(d.env.map((e) => '${e.name}=${e.value}'), ['PUID=1000', 'PGID=1000', 'TZ=Africa/Accra']);
    expect(d.docs, startsWith('https://docs.linuxserver.io/'));
    final s = TemplateDetail.tryParse(body('template_detail_secret_690'))!;
    final pw = s.env.firstWhere((e) => e.secret);
    expect(pw.name, 'PASSWORD');
    expect(pw.value, ''); // the phone makes it
  });

  test('a password made on the phone', () {
    final a = newAppPassword(), b = newAppPassword();
    expect(a.length, 24);
    expect(a, isNot(b));
    expect(RegExp(r'^[A-Za-z0-9]{24}$').hasMatch(a), isTrue);
    expect(newAppPassword(Random(1)), newAppPassword(Random(1)));
    expect(listenWords('vpn'), 'VPN only');
    expect(listenWords('127.0.0.1'), 'This server only');
    expect(listenWords(''), 'All addresses');
  });

  test('started, and the job it is followed by', () {
    final r = TemplateStarted.tryParse(body('template_run_690'))!;
    expect(r.name, 'code');
    final st = TemplateStarted.tryParse(body('template_stack_690'))!;
    expect(st.name, 'blog');
    expect(st.vpnPorts, [8086]);
    final j = TemplateJob.tryParse(body('template_job_done_690'))!;
    expect(j.ok, isTrue);
    expect(j.container, 'c' * 64);
    expect(j.lines.last, 'Started code');
    expect(TemplateJob.tryParse(env({'id': 'abcdef0123456789', 'status': 'done', 'container': 'evil'}))!.container, isNull);
  });

  test('odd values are left out, never invented', () {
    expect(TemplateList.tryParse(env({'vpn': true})), isNull);
    final l = TemplateList.tryParse(env({'templates': [{'id': '../x'}, {'id': 'ok', 'icon': '../x', 'source': 'evil', 'kind': 'weird', 'needs': [1, 'the host network']}]}))!;
    final t = l.templates.single;
    expect(t.icon, isNull);
    expect(t.source, 'panel');
    expect(t.kind, 'container');
    expect(t.needs, ['the host network']);
    expect(t.canRun, isFalse);
    expect(TemplateDetail.tryParse(env({'id': 'x', 'ports': [{'host': 70000, 'container': 80}]})), isNull); // every port, or none
    final d = TemplateDetail.tryParse(env({'id': 'x', 'docs': 'http://plain.example', 'ports': [{'host': 80, 'container': 80, 'ip': '0.0.0.0', 'proto': 'sctp'}],
        'env': [{'name': 'BAD NAME', 'value': '1'}], 'volumes': [{'source': 'a', 'target': 'relative'}]}))!;
    expect(d.docs, '');
    expect(d.ports.single.ip, '');
    expect(d.ports.single.proto, 'tcp');
    expect(d.env, isEmpty);
    expect(d.volumes, isEmpty);
    expect(containerNameRe.hasMatch('My.App-1'), isTrue);
    expect(stackNameRe.hasMatch('My.App-1'), isFalse);
  });

  test('administrators on a full phone only; checked again before it starts', () {
    final c = Capabilities.tryParse(env({'api_version': 1, 'capabilities': {'view': true, 'templates': true}, 'features': {'templates': true}}))!;
    expect(c.templates, isTrue);
    expect(Capabilities.tryParse(env({'api_version': 1, 'capabilities': {'view': true}}))!.templates, isFalse);
    expect(src('lib/dashboard_page.dart'), contains("(caps?.feature('templates') ?? false) && (caps?.templates ?? false)"));
    final page = src('lib/templates_page.dart');
    expect(page, contains('needs: (c) => c.templates'));
    expect(page, contains('newAppPassword()'));
    expect(page, contains('newIdempotencyKey()'));
  });
}
