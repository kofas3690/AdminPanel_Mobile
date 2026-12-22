import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/api.dart';
import 'package:adminpanel_mobile/models.dart';
import 'package:adminpanel_mobile/safety.dart';
import 'package:adminpanel_mobile/signin.dart';
import 'package:adminpanel_mobile/store.dart';
import 'package:adminpanel_mobile/ui.dart';
import 'safety_test.dart' show MemKv, FakeAuth;

/// New sign-in alerts (panel 7.9.77, app 0.75.5): the alert's sheet, and Not me.
AppEvent ev({String user = 'boss', String session = '0123456789abcdef'}) => AppEvent.tryParse({
      'id': 'evt_000042', 'type': 'signin_new', 'severity': 'warning', 'title': 'New sign-in to $user',
      'detail': 'From 203.0.113.7, Chrome on Linux: from a browser this account has not used before.',
      'target': {'kind': 'account', 'name': user}, 'created': 1797900000,
      'deep_link': {'screen': 'signin', 'params': {'session': session, 'user': user, 'ip': '203.0.113.7', 'device': 'Chrome on Linux'}},
    })!;

void main() {
  test('what the alert says', () {
    final i = SigninInfo.of(ev());
    expect(i.account, 'boss');
    expect(i.ip, '203.0.113.7');
    expect(i.device, 'Chrome on Linux');
    expect(i.session, '0123456789abcdef');
    expect(SigninInfo.of(ev(session: 'not-a-session')).session, '');
    expect(isSigninEvent('signin_new'), isTrue);
    expect(isSigninEvent('service_failed'), isFalse);
  });

  test('the panel\'s answer to Not me', () {
    final r = NotMeResult.tryParse({'ok': true, 'data': {'ended': true, 'account': 'boss', 'ip': '203.0.113.7', 'next': 'Change the password of boss on the web panel.'}})!;
    expect(r.ended, isTrue);
    expect(r.words, 'Signed out. Change the password of boss on the web panel.');
    expect(NotMeResult.tryParse({'ok': true, 'data': {'ended': false, 'account': 'boss'}})!.words, startsWith('That sign-in had already ended.'));
    expect(NotMeResult.tryParse({'ok': true, 'data': {'account': 'boss'}}), isNull);
  });

  for (final b in Brightness.values) {
    testWidgets('Not me is offered to the account\'s own phone and to an administrator, not to others (${b.name})', (t) async {
      final s = Safety(PairingStore(kv: MemKv()), auth: FakeAuth());
      await t.runAsync(s.load);
      final g = Guard(safety: s, serverName: 'Web', hostname: 'web-01', fresh: () async => null);
      final c = PanelClient('192.0.2.1:8443', 'AA');
      Widget app(bool mine, bool any, AppEvent e) => MaterialApp(
            theme: buildTheme(b == Brightness.light ? AppColors.light : AppColors.dark, b),
            home: Scaffold(body: SingleChildScrollView(child: SigninSheet(client: c, event: e, guard: g, mine: mine, canAny: any, onRevoked: () async {}))),
          );
      await t.pumpWidget(app(true, false, ev()));
      expect(find.text('New sign-in to boss'), findsOneWidget);
      expect(find.text('Chrome on Linux'), findsOneWidget);
      expect(find.text('Not me: sign it out'), findsOneWidget);
      await t.pumpWidget(app(false, true, ev(user: 'ama')));
      expect(find.text('Not me: sign it out'), findsOneWidget);
      await t.pumpWidget(app(false, false, ev(user: 'ama')));
      expect(find.text('Not me: sign it out'), findsNothing);
      expect(find.textContaining("Only ama's phones"), findsOneWidget);
      await t.pumpWidget(app(true, true, ev(session: '')));
      expect(find.text('Not me: sign it out'), findsNothing);
      expect(find.textContaining('Security page'), findsOneWidget);
      expect(t.takeException(), isNull);
      c.close();
    });
  }
}
