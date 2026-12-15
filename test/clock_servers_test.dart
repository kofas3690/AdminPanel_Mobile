import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/clock.dart';
import 'package:adminpanel_mobile/models.dart';

/// Time servers on the phone (panel 7.9.36, app 0.62.0): real answers from the panel's own code, and odd values.
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];
Map<String, dynamic> env(Map<String, dynamic> data) => {'ok': true, 'data': data};

void main() {
  test('chrony reaches none of its servers (NTS blocked)', () {
    final h = ClockHealth.tryParse(body('clock_unreached_7936'))!;
    expect(h.service, 'chrony');
    expect(h.servers, isEmpty);
    expect(h.chrony.length, 5);
    expect(h.chrony.first.name, '1.2.3.4');
    expect(h.chrony.first.words, 'not reached');
    expect(h.chrony.first.usable, isFalse);
    expect(h.chrony.first.tone, 'muted');
    expect(h.noneReached, isTrue);
    expect(h.serversSettable, isTrue);
  });

  test('servers set: one answered, the clock synchronized', () {
    final r = ClockServersSet.tryParse(body('clock_servers_7936'))!;
    expect(r.servers, ['pool.ntp.org', 'time.google.com']);
    expect(r.reached, isTrue);
    expect(r.clock.servers, ['pool.ntp.org', 'time.google.com']);
    expect(r.clock.synced, isTrue);
    expect(r.clock.noneReached, isFalse);
    expect(r.words, 'Done. A new time server answered and the clock is synchronized.');
  });

  test('back to the system\'s own', () {
    final r = ClockServersSet.tryParse(body('clock_servers_clear_7936'))!;
    expect(r.servers, isEmpty);
    expect(r.clock.servers, isEmpty);
    expect(r.words, startsWith('Done. Only the system'));
  });

  test('an older panel (6.66.0) sends neither: nothing is invented', () {
    final h = ClockHealth.tryParse(body('clock_far_666'))!;
    expect(h.servers, isEmpty);
    expect(h.chrony, isEmpty);
    expect(h.noneReached, isFalse);
  });

  test('odd values are left out', () {
    final h = ClockHealth.tryParse(env({
      'available': true, 'service': 'systemd-timesyncd',
      'servers': ['pool.ntp.org', 'Bad Name', 7, '-o', 'a', 'b', 'c', 'd'],
      'chrony': [{'name': 'x', 'state': '!'}, {'name': '', 'state': '*'}, 'no', {'name': 'ok.example', 'state': '+'}],
    }))!;
    expect(h.servers, ['pool.ntp.org', 'a']); // the first 5, then the odd ones left out
    expect(h.chrony.map((x) => x.name), ['ok.example']);
    expect(h.chrony.single.words, 'usable');
    expect(h.serversSettable, isTrue);
    expect(ClockHealth.tryParse(env({'available': true, 'service': 'ntpsec'}))!.serversSettable, isFalse);
    expect(ClockServersSet.tryParse(env({'servers': 'x', 'clock': {'available': true}})), isNull);
    expect(ClockServersSet.tryParse(env({'servers': [], 'reached': 'yes', 'clock': {'available': true}}))!.reached, isNull);
    expect(ClockServersSet.tryParse(env({'servers': ['pool.ntp.org'], 'reached': false, 'clock': {'available': true}}))!.words, contains('UDP port 123'));
  });

  test('what can be typed', () {
    expect(parseTimeServers(' Pool.NTP.org, time.google.com;192.0.2.1  2001:db8::1 '), ['pool.ntp.org', 'time.google.com', '192.0.2.1', '2001:db8::1']);
    expect(parseTimeServers(''), isEmpty);
    expect(parseTimeServers('pool.ntp.org pool.ntp.org'), ['pool.ntp.org']);
    expect(parseTimeServers('a b c d e f'), isNull);
    expect(parseTimeServers('x;reboot now'), ['x', 'reboot', 'now']);
    expect(parseTimeServers('pool.ntp.org/x'), isNull);
    expect(parseTimeServers('-o'), isNull);
  });

  test('capability', () {
    expect(Capabilities.tryParse(env({'role': 'admin', 'read_only': false, 'capabilities': {'view': true, 'clock_servers': true}, 'features': {'clock_servers': true}}))?.clockServers, isTrue);
    expect(Capabilities.tryParse(env({'role': 'operator', 'read_only': false, 'capabilities': {'view': true}, 'features': {}}))?.clockServers, isFalse);
  });
}
