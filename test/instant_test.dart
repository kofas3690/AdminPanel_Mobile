import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/models.dart';

/// Instant alerts (0.38.0, panel 6.48.0): reading the panel's registration and its wake-ups, and what the settings say.
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];

void main() {
  group('registration from a real 6.48.0 panel', () {
    test('a phone woken through the ntfy app', () {
      final d = DeviceReg.tryParse(body('notifications_device_unifiedpush'))!;
      expect(d.registered, isTrue);
      expect(d.instant, isTrue);
      expect(d.panelCanInstant, isTrue);
      expect(d.pushServer, 'ntfy.sh');
      expect(d.providers, ['poll', 'unifiedpush']);
    });
    test('a phone on the 15-minute check, on a panel that can do instant', () {
      final d = DeviceReg.tryParse(body('device_registered'))!;
      expect(d.instant, isFalse);
      expect(d.panelCanInstant, isTrue);
    });
    test('an older panel', () {
      const d = DeviceReg(registered: true, provider: 'poll', providers: ['poll']);
      expect(d.panelCanInstant, isFalse);
    });
  });

  group('wake-ups', () {
    test('text or bytes', () {
      expect(wakeSeq('{"v": 1, "seq": 42}'), 42);
      expect(wakeSeq(utf8.encode('{"v":1,"seq":7}')), 7);
    });
    test('anything else is not a wake-up', () {
      for (final x in <Object?>[null, '', 'hello', '{"v": 2, "seq": 3}', '{"v": 1, "seq": "3"}', '{"v": 1, "seq": -1}', '[1]', 12, 'x' * 600]) {
        expect(wakeSeq(x), 0, reason: '$x');
      }
    });
  });

  group('what the settings say', () {
    test('off', () => expect(deliveryLine(null, android: true), startsWith('Off.')));
    test('instant names the push server', () {
      final d = DeviceReg.tryParse(body('notifications_device_unifiedpush'))!;
      expect(deliveryLine(d, android: true), allOf(contains('instant'), contains('ntfy.sh')));
    });
    test('the 15-minute check suggests ntfy only where it helps', () {
      final d = DeviceReg.tryParse(body('device_registered'))!;
      expect(deliveryLine(d, android: true), allOf(contains('15 minutes'), contains('ntfy')));
      expect(deliveryLine(d, android: false), isNot(contains('ntfy')));
      const old = DeviceReg(registered: true, provider: 'poll', providers: ['poll']);
      expect(deliveryLine(old, android: true), isNot(contains('ntfy')));
    });
  });

  test('the app starts without a screen when woken in the background', () {
    final main = File('lib/main.dart').readAsStringSync();
    expect(main, contains('Future<void> main(List<String> args)'));
    expect(main.indexOf('await initInstant()'), lessThan(main.indexOf('runApp(')));
    expect(main.indexOf('if (isWakeStart(args)) return;'), lessThan(main.indexOf('runApp(')));
  });
}
