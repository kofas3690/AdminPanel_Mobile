import 'dart:convert';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/api.dart';
import 'package:adminpanel_mobile/signin_known.dart';
import 'package:adminpanel_mobile/ui.dart';

/// 0.76.19 (panel 7.9.99): failed sign-in attempts. The fixture is an answer from the panel's own code
/// (tests/test_signin_failed.py): three wrong passwords from one place, and one right password with a wrong code.
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];

void main() {
  test('the failed attempts (a real answer)', () {
    final k = KnownSignins.tryParse(body('signin_failed_799'))!;
    expect(k.failed.length, 2);
    expect(k.failed.first.passwordKnown, isTrue);
    expect(k.failed.first.what, 'Right password, wrong code');
    expect(k.failed.last.count, 3);
    expect(k.failed.last.what, 'Wrong password ×3');
    expect(k.failed.last.browser, 'Chrome on Linux');
    expect(k.passwordKnown, isTrue);
    expect(KnownSignins.tryParse(body('signin_known_789'))!.failed, isEmpty); // an older panel
    expect(FailedSignin.tryParse({'last': 5, 'kind': 'odd', 'locked': true})!.what, 'Wrong password, locked out');
  });

  testWidgets('the page warns when the password is known', (t) async {
    t.view.physicalSize = const Size(1200, 2600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final c = PanelClient('192.0.2.1:8443', 'AA');
    await t.pumpWidget(MaterialApp(theme: buildTheme(AppColors.light, Brightness.light),
        home: SigninKnownPage(client: c, serverName: 'Web', onRevoked: () async {}, initial: KnownSignins.tryParse(body('signin_failed_799')))));
    expect(find.text('Failed attempts'), findsOneWidget);
    expect(find.textContaining('Someone got the password right'), findsOneWidget);
    expect(find.textContaining('Wrong password ×3'), findsOneWidget);
    expect(t.takeException(), isNull);
    c.close();
  });
}
