import 'dart:convert';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/api.dart';
import 'package:adminpanel_mobile/models.dart';
import 'package:adminpanel_mobile/signin_known.dart';
import 'package:adminpanel_mobile/ui.dart';

/// 0.76.20 (panel 7.9.101): "Someone has the password of <account>": the right password with a wrong code, told at once.
/// The fixture is the panel's own answer (tests/test_signin_guess.py), as an administrator's phone sees it.
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];

void main() {
  final page = NotificationPage.tryParse(body('signin_password_known_79101'))!;
  final e = page.items.first;

  test('the alert (a real answer)', () {
    expect(page.items.length, 1);
    expect(isPasswordKnownEvent(e.type), isTrue);
    expect(e.critical, isTrue);
    expect(e.title, 'Someone has the password of ama');
    expect(e.screen, 'signins');
    expect(e.targetName, 'ama');
    expect(e.params['ip'], '203.0.113.99');
    expect(e.params['device'], 'Chrome on Linux');
  });

  test('whose sign-ins it opens', () {
    expect(passwordKnownAccount(e, me: 'boss', canAny: true), 'ama');   // an administrator: that account
    expect(passwordKnownAccount(e, me: 'ama', canAny: true), isNull);   // the account itself: its own
    expect(passwordKnownAccount(e, me: 'boss', canAny: false), isNull); // may not open another's: its own
    expect(passwordKnownAccount(const AppEvent(id: 'evt_000001', type: 'signin_password_known', severity: 'critical', title: 't'), me: 'boss', canAny: true), isNull);
  });

  testWidgets("the page opens on that account's lists", (t) async {
    t.view.physicalSize = const Size(1200, 2600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final c = PanelClient('192.0.2.1:8443', 'AA');
    await t.pumpWidget(MaterialApp(theme: buildTheme(AppColors.light, Brightness.light),
        home: SigninKnownPage(client: c, serverName: 'Web', onRevoked: () async {}, account: 'ama', initial: KnownSignins.tryParse(body('signin_failed_799')))));
    expect(find.text('Where ama signed in from'), findsOneWidget);
    expect(find.text('Failed attempts'), findsOneWidget);
    expect(find.textContaining('Someone got the password right'), findsOneWidget);
    expect(t.takeException(), isNull);
    c.close();
  });
}
