import 'dart:convert';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/clock.dart';
import 'package:adminpanel_mobile/clock_skew.dart';
import 'package:adminpanel_mobile/models.dart';
import 'package:adminpanel_mobile/ui.dart';

/// Fix the clock from the phone (panel 7.9.74, app 0.75.2): Home compares the server's clock with the phone's and, past
/// 2 minutes, offers to set it to the phone's time.
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];

void main() {
  test('the gap is measured from the middle of the request', () {
    final now = DateTime(2026, 12, 22, 12).millisecondsSinceEpoch;
    expect(clockSkew(now, now + 400, now / 1000 + 0.2), closeTo(0, 0.001));             // in step
    expect(clockSkew(now, now + 400, now / 1000 - 6 * 3600), closeTo(6 * 3600 + 0.2, 0.01));   // 6 h behind
    expect(clockSkew(now, now + 400, now / 1000 + 300)! < 0, isTrue);                    // ahead
    expect(clockSkew(now, now + 400, null), isNull);                                       // an older panel without time
    expect(clockSkew(now, now + 15000, now / 1000), isNull);                               // a slow answer: no judgement
  });

  test('only past 2 minutes is it far off', () {
    expect(clockFarOff(null), isFalse);
    expect(clockFarOff(119), isFalse);
    expect(clockFarOff(-119), isFalse);
    expect(clockFarOff(121), isTrue);
    expect(clockFarOff(-6 * 3600), isTrue);
  });

  test('the gap in words', () {
    expect(skewAmount(6 * 3600 + 2 * 60 + 5), '6 h 2 min');
    expect(skewAmount(-3 * 60), '3 min');
    expect(skewAmount(30), '1 min');
    expect(skewAmount(3600), '1 h');
    expect(skewAmount(2 * 86400 + 4 * 3600), '2 days 4 h');
    expect(skewAmount(86400), '1 day');
    expect(skewSentence(21720), "The server's clock is 6 h 2 min behind your phone's.");
    expect(skewSentence(-300), "The server's clock is 5 min ahead of your phone's.");
  });

  test('the panel\'s answer after setting the clock (a real answer)', () {
    final r = ClockSet.tryParse(body('clock_set_774'))!;
    expect(r.offset, 21600);
    expect(r.ntp, 'on');
    expect(r.service, 'chrony');
    expect(r.rtc, isTrue);
    expect(r.clock?.synced, isTrue);
    expect(ClockSet.tryParse({'ok': true, 'data': {'offset': 'x'}}), isNull);
    expect(ClockSet.tryParse({'ok': true, 'data': {'offset': -60}})!.rtc, isFalse);
  });

  test('the summary carries the server\'s clock, and the capability is read', () {
    final s = Summary.fromJson({'hostname': 'h', 'time': 1797900000.25});
    expect(s.serverTime, 1797900000.25);
    expect(Summary.fromJson({'hostname': 'h'}).serverTime, isNull);
    final c = Capabilities.tryParse({'ok': true, 'data': {'capabilities': {'clock_set': true}, 'features': {'clock_set': true}}});
    expect(c, isNotNull);
    expect(c!.clockSet, isTrue);
    expect(c.feature('clock_set'), isTrue);
  });

  for (final b in Brightness.values) {
    testWidgets('the warning offers Fix the clock only when this phone may (${b.name})', (t) async {
      var fixed = 0, hidden = 0;
      Widget app(VoidCallback? onFix) => MaterialApp(
            theme: buildTheme(b == Brightness.light ? AppColors.light : AppColors.dark, b),
            home: Scaffold(body: ListView(children: [
              ClockSkewCard(skew: 21720, onFix: onFix, onOpen: () {}, onHide: () => hidden++),
            ])),
          );
      await t.pumpWidget(app(() => fixed++));
      expect(find.text("The server's clock is 6 h 2 min behind your phone's."), findsOneWidget);
      await t.tap(find.text('Fix the clock'));
      expect(fixed, 1);
      await t.tap(find.text('Not now'));
      expect(hidden, 1);
      await t.pumpWidget(app(null));
      expect(find.text('Fix the clock'), findsNothing);
      expect(find.text('Date & time'), findsOneWidget);
      expect(find.textContaining('An administrator can fix it'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
