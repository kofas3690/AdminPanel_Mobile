import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/models.dart';
import 'package:adminpanel_mobile/vpn.dart';

/// VPN alerts as the panel's own 6.41.0 code produces them (test/fixtures/README.md).
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];

void main() {
  final page = NotificationPage.tryParse(body('notifications_vpn_641'))!;
  test('VPN alerts arrive as ordinary alert-list events', () {
    expect(page.items.map((e) => e.type).toList(),
        ['vpn_unprotected', 'vpn_recovered', 'vpn_recovered', 'vpn_unprotected', 'vpn_down', 'vpn_server_lost']);
    expect(page.counts.unreadCritical, 2);
  });
  test('every one opens the VPN screen', () {
    expect(page.items.every((e) => e.screen == 'vpn'), isTrue);
    expect(page.items.every((e) => isVpnEvent(e.type)), isTrue);
  });
  test('a lost server names it, and its recovery is calm', () {
    final lost = page.items.last;
    expect(lost.title, 'Server debian lost its VPN link');
    expect(lost.severity, 'warning');
    expect(lost.targetKind, 'vpn_server');
    expect(lost.targetName, '10.77.0.129');
    final back = page.items.firstWhere((e) => e.title == 'Server debian is back on the VPN');
    expect(back.severity, 'ok');
    expect(back.critical, isFalse);
  });
  test('the tunnel being down is critical', () {
    final down = page.items.firstWhere((e) => e.type == 'vpn_down');
    expect(down.critical, isTrue);
    expect(down.title, 'The VPN is not running');
  });
  test('only VPN types count as VPN alerts', () {
    expect(isVpnEvent('vpn_port_closed'), isTrue);
    expect(isVpnEvent('vpn_panel_open'), isTrue); // 6.44.0: opens the VPN screen like the others
    expect(isVpnEvent('vpn_something_new'), isTrue); // a newer panel's type still gets the VPN icon
    expect(isVpnEvent('service_failed'), isFalse);
    expect(isVpnEvent('backup_vpn'), isFalse);
  });
}
