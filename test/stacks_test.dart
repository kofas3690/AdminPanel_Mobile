import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/models.dart';
import 'package:adminpanel_mobile/stacks.dart';

/// Stacks on the phone (panel 6.89.0, app 0.51.0): real answers from the panel's own code (*_689), and odd values.
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];
Map<String, dynamic> env(Map<String, dynamic> data) => {'ok': true, 'data': data};
String src(String path) => File(path).readAsStringSync().replaceAll('\r\n', '\n');
final a64 = 'a' * 64;

void main() {
  test('the list: containers, updates, the VPN and automatic updates', () {
    final l = StackList.tryParse(body('stacks_list_689'))!;
    expect(l.installed && l.compose, isTrue);
    expect(l.stacks.map((s) => s.name), ['blog', 'git']);
    final b = l.stacks.first, g = l.stacks[1];
    expect(b.running, 2);
    expect(b.total, 2);
    expect(b.word, 'Running');
    expect(b.tone, 'ok');
    expect(b.updates, 1);
    expect(b.vpn, ['10.77.0.130:8086']);
    expect(b.autoUpdate, isTrue);
    expect(b.autoUpdateHeld, isFalse);
    expect(b.icon, 'wordpress');
    expect(b.services.map((s) => s.service), ['app', 'db']);
    expect(b.containers.first.hasUpdate, isTrue);
    expect(b.containers.first.row.word, 'Running');
    expect(g.down, isTrue);
    expect(g.word, 'Not deployed');
    expect(g.tone, 'muted');
    expect(g.autoUpdateHeld, isTrue);
    expect(l.headline, '2 stacks, 1 deployed, 1 newer image');
  });

  test('the words for a stack that is partly up or stopped', () {
    StackRow one(List<String> states) => StackRow.tryParse({'name': 'x', 'containers': [
      for (var i = 0; i < states.length; i++) {'id': '${'$i' * 1}${'a' * 63}', 'state': states[i]},
    ]})!;
    expect(one(['running', 'exited']).word, '1 of 2 running');
    expect(one(['running', 'exited']).tone, 'warn');
    expect(one(['exited']).word, 'Stopped');
    expect(one(['exited']).tone, 'bad');
  });

  test('the log: service, time and text; following drops what is shown already', () {
    final l = StackLog.tryParse(body('stack_logs_689'))!;
    expect(l.lines.length, 2);
    expect(l.lines.first.service, 'app-1');
    expect(l.lines.first.line.text, 'WordPress ready');
    expect(l.lines.first.line.at, isNotNull);
    expect(l.lines[1].service, 'db-1');
    expect(l.now, greaterThan(0));
    final again = [l.lines[1], StackLogLine.parse('app-1  | 2026-12-02T10:00:09.000000000Z new')];
    expect(newerStackLines(l.lines, again).map((x) => x.line.text), ['new']);
    expect(StackLogLine.parse('no service here').service, '');
  });

  test('an action is a job, followed until it ends', () {
    final a = StackActed.tryParse(body('stack_action_689'))!;
    expect(a.action, 'deploy');
    expect(a.job.length, 16);
    final done = StackJob.tryParse(body('stack_job_done_689'))!;
    expect(done.ok, isTrue);
    expect(done.running, isFalse);
    expect(done.title, 'Deploy stack blog');
    expect(done.lines.first, contains('Started'));
    final failed = StackJob.tryParse(body('stack_job_failed_689'))!;
    expect(failed.ok, isFalse);
    expect(failed.error, contains('Could not download'));
    expect(StackActed.tryParse(env({'action': 'delete', 'job': 'abcdef0123456789'})), isNull);
    expect(StackJob.tryParse(env({'id': 'abcdef0123456789', 'status': 'maybe'})), isNull);
  });

  test('odd values are left out, never invented', () {
    expect(StackList.tryParse(env({'stacks': []})), isNull);
    final l = StackList.tryParse(env({'installed': true, 'stacks': [
      {'name': '../etc'},
      {'name': 'ok', 'icon': '../x', 'vpn': ['evil.example:1', '10.77.0.130:3001', 7], 'containers': [{'id': 'short'}, {'id': a64, 'state': 'melted', 'update': 'soon'}]},
    ]}))!;
    expect(l.stacks.single.name, 'ok');
    final s = l.stacks.single;
    expect(s.icon, isNull);
    expect(s.vpn, ['10.77.0.130:3001']);
    expect(s.containers.single.state, '');
    expect(s.containers.single.update, '');
    expect(l.compose, isTrue); // an older answer without the flag
  });

  test('container events open the Containers screen', () {
    expect(isContainerEvent('container_update_rolled_back'), isTrue);
    expect(isContainerEvent('container_unhealthy'), isTrue);
    expect(isContainerEvent('service_failed'), isFalse);
    expect(src('lib/notifications_page.dart'), contains('isContainerEvent(t) => Icons.view_in_ar_rounded'));
  });

  test('administrators on a full phone only, and no editing or deleting from here', () {
    final c = Capabilities.tryParse(env({'api_version': 1, 'capabilities': {'view': true, 'stacks_view': true, 'stack_actions': true}, 'features': {'stacks': true}}))!;
    expect(c.stacksView && c.stackActions, isTrue);
    final v = Capabilities.tryParse(env({'api_version': 1, 'capabilities': {'view': true}}))!;
    expect(v.stacksView || v.stackActions, isFalse);
    final dash = src('lib/dashboard_page.dart');
    expect(dash, contains("(caps?.feature('stacks') ?? false) && (caps?.stacksView ?? false)"));
    expect(dash, contains('canAct: caps?.stackActions ?? false'));
    final page = src('lib/stacks_page.dart');
    expect(page, contains('needs: (c) => c.stackActions'));
    expect(page, isNot(contains("'delete'")));
    expect(stackActions, ['deploy', 'update', 'down']);
  });
}
