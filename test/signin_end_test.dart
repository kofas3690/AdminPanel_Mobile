import 'dart:convert';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/api.dart';
import 'package:adminpanel_mobile/signin_known.dart';
import 'package:adminpanel_mobile/ui.dart';

/// 0.76.18 (panel 7.9.97): end a session from the recent sign-ins. The fixture is an answer from the panel's own code
/// (tests/test_signin_end.py), just after a phone ended one.
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];

void main() {
  test('an active row carries its id; an ended one does not (a real answer)', () {
    final k = KnownSignins.tryParse(body('signin_end_797'))!;
    final active = k.recent.where((r) => r.session == 'active').toList();
    expect(active, isNotEmpty);
    expect(active.every((r) => r.id != null && r.id!.length == 16), isTrue);
    expect(k.recent.where((r) => r.session == 'ended').every((r) => r.id == null), isTrue);
    expect(RecentSignin.tryParse({'t': 1, 'session': 'active', 'id': 'not-hex'})!.id, isNull);
  });

  testWidgets('End it on still-signed-in rows, with a question first', (t) async {
    t.view.physicalSize = const Size(1200, 2600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final c = PanelClient('192.0.2.1:8443', 'AA');
    final k = KnownSignins.tryParse(body('signin_end_797'))!;
    await t.pumpWidget(MaterialApp(theme: buildTheme(AppColors.light, Brightness.light),
        home: SigninKnownPage(client: c, serverName: 'Web', onRevoked: () async {}, initial: k)));
    expect(find.text('End it'), findsNWidgets(k.recent.where((r) => r.session == 'active').length));
    await t.tap(find.text('End it').first);
    await t.pumpAndSettle();
    expect(find.text('End this session?'), findsOneWidget);
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(find.text('End this session?'), findsNothing);
    expect(t.takeException(), isNull);
    c.close();
  });
}
