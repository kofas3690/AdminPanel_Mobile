import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/approvals.dart';
import 'package:adminpanel_mobile/models.dart';
import 'package:adminpanel_mobile/power.dart';

/// Restart and shut down from the phone (panel 6.93.0, app 0.53.0): real answers from the panel's own code (*_693), and odd values.
Map<String, dynamic> fixture(String name) => jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map<String, dynamic>;
Object? body(String name) => fixture(name)['body'];
Map<String, dynamic> env(Map<String, dynamic> data) => {'ok': true, 'data': data};
String src(String path) => File(path).readAsStringSync().replaceAll('\r\n', '\n');

void main() {
  test('switched off: nothing at once, an approval can be asked for', () {
    final s = PowerState.tryParse(body('power_state_off_693'))!;
    expect(s.host, isNotEmpty);
    expect(s.allowed, isFalse);
    expect(s.canNow, isFalse);
    expect(s.canRequest, isTrue);
    expect(s.busy, isFalse);
    expect(s.pending, isEmpty);
    expect(fixture('power_off_refused_693')['status'], 403);
  });

  test('switched on: an administrator\'s full phone may do it at once', () {
    final s = PowerState.tryParse(body('power_state_on_693'))!;
    expect(s.allowed, isTrue);
    expect(s.canNow, isTrue);
    final c = Capabilities.tryParse(body('capabilities_power_693'))!;
    expect(c.powerNow, isTrue);
    expect(c.feature('power'), isTrue);
    expect(Capabilities.tryParse(env({'api_version': 1, 'capabilities': {'view': true}}))!.powerNow, isFalse);
  });

  test('started, and the refusals the panel gives', () {
    final r = PowerStarted.tryParse(body('power_reboot_693'))!;
    expect(r.action, 'reboot');
    expect(r.message, contains('restarting'));
    final o = PowerStarted.tryParse(body('power_poweroff_693'))!;
    expect(o.action, 'poweroff');
    expect(o.message, contains('shutting down'));
    expect(fixture('power_reboot_693')['status'], 202);
    expect(fixture('power_wrong_name_693')['status'], 400);
    expect(fixture('power_update_running_693')['status'], 409);
  });

  test('shut down through a two-person approval', () {
    final a = Approval.tryParse((body('approval_poweroff_693') as Map)['data'])!;
    expect(a.action, 'poweroff');
    expect(a.label, startsWith('Shut down '));
    expect(a.pending, isTrue);
    expect(approvalActionWord('poweroff'), 'Shut down');
    expect(approvalActionNames, contains('poweroff'));
  });

  test('odd values are left out, never invented', () {
    expect(PowerState.tryParse(env({'allowed': true})), isNull);
    expect(PowerState.tryParse(env({'host': ''})), isNull);
    final s = PowerState.tryParse(env({'host': 'web1', 'allowed': 'yes', 'can_now': 1, 'update_running': 7,
        'pending': [{'id': 3, 'action': 'halt'}, {'id': 'x', 'action': 'reboot'}, {'id': 4, 'action': 'poweroff'}]}))!;
    expect(s.allowed, isFalse);
    expect(s.canNow, isFalse);
    expect(s.updateRunning, '');
    expect(s.pending, [(4, 'poweroff')]);
    expect(s.waiting('poweroff'), isTrue);
    expect(s.waiting('reboot'), isFalse);
    expect(PowerStarted.tryParse(env({'action': 'halt', 'host': 'web1'})), isNull);
  });

  test('the words say a shut down does not come back by itself', () {
    expect(powerWord('reboot'), 'Restart');
    expect(powerWord('poweroff'), 'Shut down');
    expect(powerImpacts('poweroff', 'web1').join(' '), contains('does NOT come back by itself'));
    expect(powerImpacts('reboot', 'web1').join(' '), contains('comes back by itself'));
  });

  test('typed name, checked again before it runs, and old panels are left alone', () {
    final page = src('lib/power_page.dart');
    expect(page, contains('typeToConfirm: true'));
    expect(page, contains('needs: (c) => c.powerNow'));
    expect(page, contains('newIdempotencyKey()'));
    final dash = src('lib/dashboard_page.dart');
    expect(dash, contains("(caps?.feature('power') ?? false) && (caps?.view ?? false)"));
    expect(dash, contains("withPower: caps?.feature('power') ?? false"));
    expect(src('lib/approvals_page.dart'), contains("a != 'poweroff' || widget.withPower"));
  });
}
