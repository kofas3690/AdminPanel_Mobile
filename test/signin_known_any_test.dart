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

  test('recent sign-ins (a real answer, panel 7.9.95)', () {
    final k = KnownSignins.tryParse(body('signin_history_795'))!;
    expect(k.recent.length, 4);
    expect(k.recent.first.ip, '192.0.2.50');
    final chrome = k.recent.firstWhere((r) => r.browser == 'Chrome on Linux');
    expect(chrome.newAddress, isTrue);
    expect(chrome.unusual, isTrue);
    expect(chrome.notes, 'new address, new browser');
    expect(chrome.session, 'ended');
    expect(k.recent.last.first, isTrue);
    expect(k.recent.last.unusual, isFalse);
    expect(KnownSignins.tryParse(body('signin_known_789'))!.recent, isEmpty); // an older panel
  });

  testWidgets('recent sign-ins on the page', (t) async {
    final c = PanelClient('192.0.2.1:8443', 'AA');
    await t.pumpWidget(MaterialApp(theme: buildTheme(AppColors.light, Brightness.light),
        home: SigninKnownPage(client: c, serverName: 'Web', onRevoked: () async {}, initial: KnownSignins.tryParse(body('signin_history_795')))));
    await t.scrollUntilVisible(find.text('Recent sign-ins'), 300);
    expect(find.text('Recent sign-ins'), findsOneWidget);
    expect(t.takeException(), isNull);
    c.close();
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
