import 'dart:convert';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/api.dart';
import 'package:adminpanel_mobile/models.dart';
import 'package:adminpanel_mobile/panel_port.dart';
import 'package:adminpanel_mobile/safety.dart';
import 'package:adminpanel_mobile/store.dart';
import 'package:adminpanel_mobile/ui.dart';
import 'safety_test.dart' show MemKv, FakeAuth;

/// The panel's port on the phone (panel 7.9.83, app 0.76.2). The fixtures are answers from the panel's own code
/// (tests/test_panel_port_v1.py).
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];

void main() {
  test('the port, the old port and until when (a real answer)', () {
    final i = PanelPortInfo.tryParse(body('panelport_783'))!;
    expect(i.port, 9443);
    expect(i.old, 8443);
    expect(i.until, isNotNull);
    expect(i.here, 9443);
    expect(i.onOld, isFalse);
    final closed = PanelPortInfo.tryParse(body('panelport_closed_783'))!;
    expect(closed.old, isNull);
    expect(closed.port, 9443);
  });

  test('odd values are dropped', () {
    final i = PanelPortInfo.tryParse({'ok': true, 'data': {'port': 70000, 'old': 'x', 'until': 5, 'here': 0}})!;
    expect(i.port, isNull);
    expect(i.old, isNull);
    expect(i.until, isNull);
    expect(PanelPortInfo(port: 9443, old: 8443, here: 8443).onOld, isTrue);
  });

  test('the capability', () {
    final c = Capabilities.tryParse({'ok': true, 'data': {'api_version': 1, 'capabilities': {'view': true, 'panelport_close': true}, 'features': {'panel_port': true}}})!;
    expect(c.panelportClose, isTrue);
    expect(c.feature('panel_port'), isTrue);
  });

  for (final b in Brightness.values) {
    testWidgets('Close the old port: for those who may, never from the old port (${b.name})', (t) async {
      final s = Safety(PairingStore(kv: MemKv()), auth: FakeAuth());
      await t.runAsync(s.load);
      final g = Guard(safety: s, serverName: 'Web', hostname: 'web-01', fresh: () async => null);
      final c = PanelClient('192.0.2.1:9443', 'AA');
      Future<void> show(PanelPortInfo i, bool canClose) => t.pumpWidget(MaterialApp(
            theme: buildTheme(b == Brightness.light ? AppColors.light : AppColors.dark, b),
            home: Scaffold(body: Padding(padding: const EdgeInsets.all(16), child: PanelPortSection(
                key: UniqueKey(), client: c, guard: g, canClose: canClose, serverName: 'Web', onRevoked: () async {}, initial: i))),
          ));
      final until = DateTime(2027, 1, 5, 13, 39).millisecondsSinceEpoch ~/ 1000;
      await show(PanelPortInfo(port: 9443, old: 8443, until: until, here: 9443), true);
      expect(find.text('9443'), findsOneWidget);
      expect(find.textContaining('The old port 8443 still answers until'), findsOneWidget);
      expect(find.text('Close the old port now'), findsOneWidget);
      await show(PanelPortInfo(port: 9443, old: 8443, until: until, here: 9443), false);
      expect(find.text('Close the old port now'), findsNothing);
      await show(PanelPortInfo(port: 9443, old: 8443, until: until, here: 8443), true);
      expect(find.text('Close the old port now'), findsNothing);
      expect(find.textContaining('This phone still uses the old port'), findsOneWidget);
      await show(const PanelPortInfo(port: 9443, here: 9443), true);
      expect(find.textContaining('old port'), findsNothing);
      expect(t.takeException(), isNull);
      c.close();
    });
  }
}
