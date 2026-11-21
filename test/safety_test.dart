import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/confirm.dart';
import 'package:adminpanel_mobile/device_auth.dart';
import 'package:adminpanel_mobile/models.dart';
import 'package:adminpanel_mobile/safety.dart';
import 'package:adminpanel_mobile/safety_page.dart';
import 'package:adminpanel_mobile/store.dart';
import 'package:adminpanel_mobile/ui.dart';

class MemKv implements KeyValue {
  final Map<String, String> m = {};
  bool broken = false, failWrites = false;
  void _c() { if (broken) throw StateError('keystore failure'); }
  @override
  Future<Map<String, String>> readAll() async { _c(); return {...m}; }
  @override
  Future<String?> read(String key) async { _c(); return m[key]; }
  @override
  Future<void> write(String key, String value) async { _c(); if (failWrites) throw StateError('write failed'); m[key] = value; }
  @override
  Future<void> delete(String key) async { _c(); m.remove(key); }
}

/// Plays back scripted outcomes and counts how often the phone's identity check was asked for.
class FakeAuth implements DeviceAuth {
  FakeAuth([List<AuthOutcome>? script]) : script = [...?script];
  final List<AuthOutcome> script;
  final List<String> reasons = [];
  @override
  Future<AuthOutcome> check(String reason) async {
    reasons.add(reason);
    return script.isEmpty ? const AuthOutcome.ok() : script.removeAt(0);
  }
}

const cancelled = AuthOutcome(AuthResult.cancelled, 'Not confirmed. Nothing was sent.');
const noLock = AuthOutcome(AuthResult.unavailable, 'This phone has no screen lock.');

void main() {
  group('typed server name', () {
    test('matches ignoring case and spaces', () {
      expect(typedMatches('atlas-web-01', 'atlas-web-01'), isTrue);
      expect(typedMatches('  ATLAS-Web-01 ', 'atlas-web-01'), isTrue);
    });
    test('does not match anything else', () {
      expect(typedMatches('atlas-web-0', 'atlas-web-01'), isFalse);
      expect(typedMatches('atlas-web-011', 'atlas-web-01'), isFalse);
      expect(typedMatches('', 'atlas-web-01'), isFalse);
    });
    test('an unknown server name can never be confirmed', () {
      expect(typedMatches('', ''), isFalse);
      expect(typedMatches('  ', ' '), isFalse);
    });
  });

  group('plugin error codes', () {
    test('every code becomes a plain message', () {
      expect(fromPlatformCode('no_fragment_activity', null).result, AuthResult.failed);
      expect(fromPlatformCode('no_fragment_activity', null).message, contains('android_local_auth'));
      for (final c in ['NotAvailable', 'NotEnrolled', 'PasscodeNotSet', 'notEnrolled']) {
        expect(fromPlatformCode(c, null).result, AuthResult.unavailable, reason: c);
      }
      for (final c in ['LockedOut', 'PermanentlyLockedOut']) {
        expect(fromPlatformCode(c, null).result, AuthResult.failed, reason: c);
      }
      expect(fromPlatformCode('weird', 'boom').message, contains('boom'));
      expect(fromPlatformCode('weird', null).message, contains('weird'));
      expect(fromPlatformCode('weird', null).ok, isFalse);
    });
  });

  group('Safety switch', () {
    test('is off when never set, on when saved, and ON when the saved choice cannot be read', () async {
      final kv = MemKv();
      var s = Safety(PairingStore(kv: kv), auth: FakeAuth());
      expect(s.requireAuth, isTrue); // before it has loaded: the safe side
      await s.load();
      expect(s.requireAuth, isFalse);
      kv.m['safety_auth'] = '1';
      s = Safety(PairingStore(kv: kv), auth: FakeAuth());
      await s.load();
      expect(s.requireAuth, isTrue);
      kv.broken = true;
      s = Safety(PairingStore(kv: kv), auth: FakeAuth());
      await s.load();
      expect(s.requireAuth, isTrue);
      expect(s.loaded, isTrue);
    });

    test('off: no identity check is asked for', () async {
      final a = FakeAuth();
      final s = Safety(PairingStore(kv: MemKv()), auth: a);
      await s.load();
      expect((await s.authorise('x')).ok, isTrue);
      expect(a.reasons, isEmpty);
    });

    test('on: the check decides', () async {
      final kv = MemKv()..m['safety_auth'] = '1';
      final a = FakeAuth([const AuthOutcome.ok(), cancelled]);
      final s = Safety(PairingStore(kv: kv), auth: a);
      await s.load();
      expect((await s.authorise('Restart nginx')).ok, isTrue);
      final r = await s.authorise('Restart nginx');
      expect(r.ok, isFalse);
      expect(r.result, AuthResult.cancelled);
      expect(a.reasons, ['Restart nginx', 'Restart nginx']);
    });

    test('turning on runs a real check first and saves only when it passes', () async {
      final kv = MemKv();
      final a = FakeAuth([cancelled, noLock, const AuthOutcome.ok()]);
      final s = Safety(PairingStore(kv: kv), auth: a);
      await s.load();
      expect(await s.setRequireAuth(true), isNotNull);
      expect(s.requireAuth, isFalse);
      expect(await s.setRequireAuth(true), contains('no screen lock'));
      expect(s.requireAuth, isFalse);
      expect(kv.m.containsKey('safety_auth'), isFalse);
      expect(await s.setRequireAuth(true), isNull);
      expect(s.requireAuth, isTrue);
      expect(kv.m['safety_auth'], '1');
    });

    test('turning off needs the check, unless the phone cannot do one', () async {
      final kv = MemKv()..m['safety_auth'] = '1';
      final a = FakeAuth([cancelled, const AuthOutcome.ok()]);
      final s = Safety(PairingStore(kv: kv), auth: a);
      await s.load();
      expect(await s.setRequireAuth(false), contains('stays on'));
      expect(s.requireAuth, isTrue);
      expect(await s.setRequireAuth(false), isNull);
      expect(s.requireAuth, isFalse);
      expect(kv.m['safety_auth'], '0');
      // lock removed from the phone: the person must not be stuck
      final kv2 = MemKv()..m['safety_auth'] = '1';
      final s2 = Safety(PairingStore(kv: kv2), auth: FakeAuth([noLock]));
      await s2.load();
      expect(await s2.setRequireAuth(false), isNull);
      expect(s2.requireAuth, isFalse);
      final kv3 = MemKv()..m['safety_auth'] = '1';
      final s3 = Safety(PairingStore(kv: kv3), auth: FakeAuth([const AuthOutcome(AuthResult.failed, 'plugin missing')]));
      await s3.load();
      expect(await s3.setRequireAuth(false), isNull);
    });

    test('a failed save leaves the switch unchanged and says so', () async {
      final kv = MemKv();
      final s = Safety(PairingStore(kv: kv), auth: FakeAuth());
      await s.load();
      kv.failWrites = true;
      expect(await s.setRequireAuth(true), contains('Could not save'));
      expect(s.requireAuth, isFalse);
    });

    test('same value is a no-op and asks for nothing', () async {
      final a = FakeAuth();
      final s = Safety(PairingStore(kv: MemKv()), auth: a);
      await s.load();
      expect(await s.setRequireAuth(false), isNull);
      expect(a.reasons, isEmpty);
    });
  });

  group('confirmation sheet', () {
    Future<(Safety, FakeAuth)> setup(WidgetTester t, {bool authOn = true, List<AuthOutcome>? script}) async {
      final kv = MemKv();
      if (authOn) kv.m['safety_auth'] = '1';
      final a = FakeAuth(script);
      final s = Safety(PairingStore(kv: kv), auth: a);
      await t.runAsync(s.load);
      return (s, a);
    }

    Widget app(Safety s, ConfirmSpec spec, void Function(bool) got, {Future<Capabilities?> Function()? fresh}) => MaterialApp(
          theme: buildTheme(AppColors.light, Brightness.light),
          home: Builder(builder: (context) => Scaffold(body: Center(child: FilledButton(
            onPressed: () async => got(await confirmAction(context, Guard(safety: s, serverName: 'Web', hostname: 'atlas-web-01', fresh: fresh ?? () async => null), spec)),
            child: const Text('open'),
          )))),
        );

    ConfirmSpec spec({bool typed = false, bool Function(Capabilities)? needs}) => ConfirmSpec(
          title: 'Install 3 updates?', action: 'Install now', destructive: true, typeToConfirm: typed,
          authReason: 'Install updates on Web', needs: needs, impacts: const ['Services may restart.']);

    FilledButton goButton(WidgetTester t) => t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Install now'));

    testWidgets('shows server, impact and the identity note; going ahead returns true', (t) async {
      final (s, a) = await setup(t);
      bool? got;
      await t.pumpWidget(app(s, spec(), (v) => got = v));
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      expect(find.text('Web'), findsOneWidget);
      expect(find.text('atlas-web-01'), findsOneWidget);
      expect(find.text('Install 3 updates?'), findsOneWidget);
      expect(find.text('Services may restart.'), findsOneWidget);
      expect(find.textContaining('fingerprint or screen lock'), findsOneWidget);
      await t.tap(find.widgetWithText(FilledButton, 'Install now'));
      await t.pumpAndSettle();
      expect(got, isTrue);
      expect(a.reasons, ['Install updates on Web']);
    });

    testWidgets('the typed name must match before the button works', (t) async {
      final (s, _) = await setup(t, authOn: false);
      bool? got;
      await t.pumpWidget(app(s, spec(typed: true), (v) => got = v));
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      expect(goButton(t).onPressed, isNull);
      await t.enterText(find.byType(TextField), 'atlas-web-0');
      await t.pump();
      expect(goButton(t).onPressed, isNull);
      await t.enterText(find.byType(TextField), 'ATLAS-WEB-01 ');
      await t.pump();
      expect(goButton(t).onPressed, isNotNull);
      await t.tap(find.widgetWithText(FilledButton, 'Install now'));
      await t.pumpAndSettle();
      expect(got, isTrue);
    });

    testWidgets('a cancelled identity check sends nothing and keeps the sheet open', (t) async {
      final (s, a) = await setup(t, script: [cancelled]);
      bool? got;
      await t.pumpWidget(app(s, spec(), (v) => got = v));
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(FilledButton, 'Install now'));
      await t.pumpAndSettle();
      expect(got, isNull); // still open: nothing was decided
      expect(find.textContaining('Nothing was sent'), findsOneWidget);
      expect(a.reasons.length, 1);
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(got, isFalse);
    });

    testWidgets('rights changed on the panel: refused and nothing is sent', (t) async {
      final (s, _) = await setup(t, authOn: false);
      bool? got;
      await t.pumpWidget(app(s, spec(needs: (c) => c.updatesRun), (v) => got = v, fresh: () async => const Capabilities(updatesRun: false)));
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(FilledButton, 'Install now'));
      await t.pumpAndSettle();
      expect(got, isNull);
      expect(find.textContaining('rights on this server changed'), findsOneWidget);
    });

    testWidgets('rights still there, or the panel cannot be asked: proceeds (the panel itself still decides)', (t) async {
      final (s, _) = await setup(t, authOn: false);
      bool? got;
      await t.pumpWidget(app(s, spec(needs: (c) => c.updatesRun), (v) => got = v, fresh: () async => const Capabilities(updatesRun: true)));
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(FilledButton, 'Install now'));
      await t.pumpAndSettle();
      expect(got, isTrue);
      got = null;
      await t.pumpWidget(app(s, spec(needs: (c) => c.updatesRun), (v) => got = v, fresh: () async => null));
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(FilledButton, 'Install now'));
      await t.pumpAndSettle();
      expect(got, isTrue);
    });
  });

  group('safety page layout', () {
    testWidgets('the text next to the switch keeps most of the width even with very large phone fonts', (t) async {
      t.view.physicalSize = const Size(720, 1600);
      t.view.devicePixelRatio = 2.0;
      addTearDown(t.view.reset);
      final s = Safety(PairingStore(kv: MemKv()), auth: FakeAuth());
      await t.pumpWidget(MaterialApp(
        theme: buildTheme(AppColors.dark, Brightness.dark),
        builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.4)), child: child!),
        home: SafetyPage(safety: s),
      ));
      await t.pumpAndSettle();
      expect(find.byType(Switch), findsOneWidget);
      final w = t.getSize(find.textContaining('Before service changes')).width;
      // 360 dp wide at 1.4x text: the room left of the icon and the switch measured 186 dp; the old SwitchListTile left far less.
      expect(w, greaterThan(160), reason: 'the explanation should not be squeezed into a narrow column (was $w)');
    });
  });
}
