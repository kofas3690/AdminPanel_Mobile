import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/panel_update.dart';

/// Update a server from the phone (panel 6.62.0, app 0.45.0): a real answer from the panel's own code, and odd values.
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];
Map<String, dynamic> env(Map<String, dynamic> data) => {'ok': true, 'data': data};

void main() {
  test('a real answer: may update, and a finished update', () {
    final u = PanelUpdate.tryParse(body('panel_update_run_662'))!;
    expect(u.host, isNotEmpty);
    expect(u.canUpdate, isTrue);
    expect(u.needsApproval, isFalse);
    final r = u.run!;
    expect(r.state, 'done');
    expect(r.from, '6.61.0');
    expect(r.by, 'ops');
    expect(r.running, isFalse);
    expect(r.line, 'Updated to 6.61.0.');
  });

  test('an older panel: none of the new fields', () {
    final u = PanelUpdate.tryParse(env({'current': '6.61.0', 'latest': '6.62.0', 'newer': true}))!;
    expect(u.host, '');
    expect(u.canUpdate, isFalse);
    expect(u.needsApproval, isFalse);
    expect(u.run, isNull);
  });

  test('running and failed', () {
    final r = SelfRun.tryParse({'state': 'running', 'step': 'upgrade', 'words': 'Installing the updates', 'tail': ['a', 'b']})!;
    expect(r.running, isTrue);
    expect(r.line, 'Installing the updates...');
    final f = SelfRun.tryParse({'state': 'failed', 'error': 'Refreshing the package lists failed (exit status 100). Nothing was installed.', 'tail': ['E: x']})!;
    expect(f.line, startsWith('Refreshing the package lists failed'));
    expect(f.tail, ['E: x']);
  });

  test('odd values are left out, never invented', () {
    expect(SelfRun.tryParse({'state': 'exploded'}), isNull);
    expect(SelfRun.tryParse('x'), isNull);
    final r = SelfRun.tryParse({'state': 'done', 'step': 'rm -rf', 'version': 'v1', 'from': 5, 'tail': [1, 'ok', for (var i = 0; i < 30; i++) 'l$i']})!;
    expect(r.step, '');
    expect(r.version, '');
    expect(r.from, '');
    expect(r.line, 'Updated.');
    expect(r.tail.length, 15);
    expect(r.tail.first, 'ok');
    final u = PanelUpdate.tryParse(env({'current': '6.61.0', 'host': 'bad host; rm', 'can_update': 'yes', 'run': {'state': 'none'}}))!;
    expect(u.host, '');
    expect(u.canUpdate, isFalse);
    expect(u.run!.state, 'none');
  });
}
