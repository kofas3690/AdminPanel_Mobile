import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/models.dart';
import 'package:adminpanel_mobile/push.dart';

/// Answers produced by the panel's own 6.12.0 route code (test/fixtures/README.md).
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];
Map<String, dynamic> env(Map<String, dynamic> data) => {'ok': true, 'data': data};

void main() {
  group('capabilities 6.12.0', () {
    test('admin on a full phone may see push', () {
      final c = Capabilities.tryParse(body('capabilities_admin_612'))!;
      expect(c.pushInfo, isTrue);
      expect(c.feature('push'), isTrue);
    });
    test('operator and read-only phones may not', () {
      expect(Capabilities.tryParse(body('capabilities_operator_612'))!.pushInfo, isFalse);
      expect(Capabilities.tryParse(body('capabilities_readonly_612'))!.pushInfo, isFalse);
    });
    test('an older panel has no push', () {
      final c = Capabilities.tryParse(body('capabilities_admin_611'))!;
      expect(c.pushInfo, isFalse);
      expect(c.feature('push'), isFalse);
    });
  });

  group('push info', () {
    test('the answer from a real panel', () {
      final i = PushInfo.tryParse(body('push_info'))!;
      expect(i.configured, isTrue);
      expect(i.enabled, isTrue);
      expect(i.hasToken, isTrue);
      expect(i.topic, startsWith('adminpanel-'));
      expect(i.link, startsWith('ntfy://'));
      expect(i.link, endsWith('?secure=false'));
    });
    test('not set up', () {
      final i = PushInfo.tryParse(env({'configured': false, 'enabled': false, 'server': 'https://ntfy.sh', 'topic': '', 'has_token': false, 'link': ''}))!;
      expect(i.configured, isFalse);
      expect(i.topic, '');
      expect(i.link, '');
    });
    test('a link that is not an ntfy address is dropped', () {
      for (final bad in ['https://evil.example/x', 'ntfy://host/topic extra', 'intent://x#Intent;end', 'ntfy://host/${'a' * 100}', 'javascript:alert(1)']) {
        final i = PushInfo.tryParse(env({'configured': true, 'topic': 'abcdefghijklmnop', 'link': bad}))!;
        expect(i.link, '', reason: bad);
      }
      final ok = PushInfo.tryParse(env({'configured': true, 'topic': 'abcdefghijklmnop', 'link': 'ntfy://ntfy.sh/abcdefghijklmnop'}))!;
      expect(ok.link, 'ntfy://ntfy.sh/abcdefghijklmnop');
    });
    test('garbage is refused, not guessed', () {
      expect(PushInfo.tryParse(null), isNull);
      expect(PushInfo.tryParse({'ok': true, 'data': {'configured': 'yes'}}), isNull);
      expect(PushInfo.tryParse({'ok': false}), isNull);
    });
    test('the topic is shortened for display only', () {
      final i = PushInfo(configured: true, topic: 'adminpanel-abcdefghijklmnopqr');
      expect(i.topicShort, contains('...'));
      expect(i.topicShort.length, lessThan(i.topic.length));
      expect(const PushInfo(topic: 'short').topicShort, 'short');
    });
  });

  group('subscribing by hand (0.38.2: the iPhone ntfy app does not open ntfy:// links)', () {
    test('ntfy.sh: leave "Use another server" off', () {
      const i = PushInfo(configured: true, enabled: true, server: 'https://ntfy.sh', topic: 'adminpanel-abcdefghijklmnop');
      expect(i.defaultServer, isTrue);
      expect(i.manualSteps.join(' '), allOf(contains('tap +'), contains('Paste'), contains('Leave "Use another server" off'), contains('Send a test message')));
      expect(i.manualSteps.any((s) => s.contains('token')), isFalse);
    });
    test('another server: say which, and the token when there is one', () {
      const i = PushInfo(configured: true, enabled: true, server: 'https://push.example.org', topic: 'adminpanel-abcdefghijklmnop', hasToken: true);
      expect(i.defaultServer, isFalse);
      expect(i.manualSteps.join(' '), allOf(contains('Switch on "Use another server" and enter https://push.example.org'), contains('access token')));
    });
    test('the topic itself is never in the steps (it is copied, not shown)', () {
      const i = PushInfo(configured: true, enabled: true, server: 'https://ntfy.sh', topic: 'adminpanel-secretsecretsecret');
      expect(i.manualSteps.join(' '), isNot(contains('secretsecret')));
    });
  });
}
