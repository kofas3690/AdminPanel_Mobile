import 'dart:convert';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/api.dart';
import 'package:adminpanel_mobile/signin_known.dart';
import 'package:adminpanel_mobile/ui.dart';

/// Where the phone's account signed in from (panel 7.9.89, app 0.76.6). The fixtures are answers from the panel's own
/// code (tests/test_signin_known.py).
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];

void main() {
  test('the lists (a real answer)', () {
    final k = KnownSignins.tryParse(body('signin_known_789'))!;
    expect(k.user, 'ama');
    expect(k.addresses.map((a) => a.value), containsAll(['192.0.2.50', '198.51.100.20']));
    expect(k.browsers.map((b) => b.value), containsAll(['Firefox on Windows', 'Chrome on Linux']));
    final old = k.addresses.firstWhere((a) => a.value == '192.0.2.50');
    expect(old.first, 1700000000);
    expect(old.last, greaterThan(old.first));
    final after = KnownSignins.tryParse(body('signin_known_forgot_789'))!;
    expect(after.addresses.map((a) => a.value), ['192.0.2.50']);
    expect(KnownSignins.tryParse({'ok': true, 'data': {'addresses': []}}), isNull);
    expect(const KnownSignins(user: 'x').isEmpty, isTrue);
    expect(KnownItem.tryParse({'value': 'a', 'first': 5})!.last, 5);
  });

  for (final b in Brightness.values) {
    testWidgets('the page, with Forget on each (${b.name})', (t) async {
      final c = PanelClient('192.0.2.1:8443', 'AA');
      final k = KnownSignins.tryParse(body('signin_known_789'))!;
      await t.pumpWidget(MaterialApp(
        theme: buildTheme(b == Brightness.light ? AppColors.light : AppColors.dark, b),
        home: SigninKnownPage(client: c, serverName: 'Web', onRevoked: () async {}, initial: k),
      ));
      expect(find.text('Where I signed in from'), findsOneWidget);
      expect(find.text('Addresses'), findsOneWidget);
      expect(find.text('Browsers'), findsOneWidget);
      expect(find.text('Firefox on Windows'), findsOneWidget);
      expect(find.text('Forget'), findsNWidgets(k.addresses.length + k.browsers.length));
      await t.tap(find.text('Forget').first);
      await t.pumpAndSettle();
      expect(find.textContaining('counts as new'), findsOneWidget);
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      await t.pumpWidget(MaterialApp(home: SigninKnownPage(key: UniqueKey(), client: c, serverName: 'Web', onRevoked: () async {},
          initial: const KnownSignins(user: 'ama'))));
      expect(find.textContaining('Nothing learned yet'), findsOneWidget);
      expect(t.takeException(), isNull);
      c.close();
    });
  }
}
