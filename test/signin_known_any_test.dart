import 'dart:convert';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/api.dart';
import 'package:adminpanel_mobile/signin_known.dart';
import 'package:adminpanel_mobile/ui.dart';

/// 0.76.14 (panel 7.9.92): an administrator on a full phone opens another account's known sign-ins. The fixture is an
/// answer from the panel's own code (tests/test_signin_known_any.py): boss looking at ama's lists.
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];

void main() {
  test('the accounts to pick from (a real answer)', () {
    final k = KnownSignins.tryParse(body('signin_known_any_792'))!;
    expect(k.user, 'ama');
    expect(k.accounts, ['ama', 'boss']);
    expect(KnownSignins.tryParse(body('signin_known_789'))!.accounts, isNull); // others get no list
  });

  testWidgets('an administrator sees the account picker; others do not', (t) async {
    final c = PanelClient('192.0.2.1:8443', 'AA');
    await t.pumpWidget(MaterialApp(theme: buildTheme(AppColors.light, Brightness.light),
        home: SigninKnownPage(client: c, serverName: 'Web', onRevoked: () async {}, initial: KnownSignins.tryParse(body('signin_known_any_792')))));
    expect(find.byType(DropdownButton<String>), findsOneWidget);
    expect(find.text('ama'), findsWidgets);
    await t.pumpWidget(MaterialApp(theme: buildTheme(AppColors.light, Brightness.light),
        home: SigninKnownPage(key: UniqueKey(), client: c, serverName: 'Web', onRevoked: () async {}, initial: KnownSignins.tryParse(body('signin_known_789')))));
    expect(find.byType(DropdownButton<String>), findsNothing);
    expect(t.takeException(), isNull);
    c.close();
  });
}
