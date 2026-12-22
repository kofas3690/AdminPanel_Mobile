import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/models.dart';

/// A panel that moved to another port (panel 7.9.76, app 0.75.4): the summary says so on the old port, and the phone
/// tries the same address with the new port.
void main() {
  test('the same address with another port', () {
    expect(PairPayload.withPort('192.168.109.133:8443', 9443), '192.168.109.133:9443');
    expect(PairPayload.withPort('panel.example.com', 9443), 'panel.example.com:9443');
    expect(PairPayload.withPort('panel.example.com:8443', 443), 'panel.example.com');
    expect(PairPayload.withPort('[fd00::5]:8443', 9443), '[fd00::5]:9443');
    expect(PairPayload.withPort('[fd00::5]', 9443), '[fd00::5]:9443');
    expect(PairPayload.withPort(' 10.0.0.5:8443 ', 10443), '10.0.0.5:10443');
  });

  test('the summary says the panel moved, only with a sane port', () {
    final s = Summary.fromJson({'hostname': 'h', 'moved': {'port': 9443, 'until': 1799000000}});
    expect(s.movedPort, 9443);
    expect(s.movedUntil, 1799000000);
    expect(Summary.fromJson({'hostname': 'h', 'moved': null}).movedPort, isNull);
    expect(Summary.fromJson({'hostname': 'h'}).movedPort, isNull);              // an older panel
    expect(Summary.fromJson({'hostname': 'h', 'moved': {'port': 70000}}).movedPort, isNull);
    expect(Summary.fromJson({'hostname': 'h', 'moved': {'port': '9443'}}).movedPort, isNull);
    expect(Summary.fromJson({'hostname': 'h', 'moved': {'port': 9443}}).movedUntil, isNull);
  });

  test('a new address gives a fresh Home, so it talks to the new port at once', () {
    // the line with Home's key: it must change with the address (0.75.4) and with a proved new certificate (0.75.6)
    final key = File('lib/main.dart').readAsLinesSync().firstWhere((l) => l.contains('key: ValueKey('), orElse: () => '');
    expect(key, contains(r'${p.id}'));
    expect(key, contains(r'${p.pairing.host}'));
    expect(key, contains(r'${p.pairing.fingerprint}'));
    final dash = File('lib/dashboard_page.dart').readAsStringSync();
    expect(dash, contains('r.movedPort != _moveTried'));   // tried once per opening, not every 5 seconds
  });
}
