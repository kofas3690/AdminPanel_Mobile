import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/models.dart';
import 'package:adminpanel_mobile/version.dart';

/// Answers captured from a real panel 6.4.0 (see test/fixtures/README.md).
Map<String, dynamic> fixture(String name) =>
    jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map<String, dynamic>;
Object? body(String name) => fixture(name)['body'];

void main() {
  group('capabilities from a real panel', () {
    test('admin phone', () {
      final c = Capabilities.tryParse(body('capabilities_admin_phone'))!;
      expect(c.apiVersion, 1);
      expect(c.serverVersion, '6.6.0');
      expect(c.role, 'admin');
      expect(c.effectiveRole, 'admin');
      expect(c.view && c.serviceActions && c.updatesRun && c.restartSchedule && c.backupRun, isTrue);
      expect(c.rebootNow, isFalse); // phones never reboot straight away
      expect(c.auditView, isFalse);
      expect(c.legacy, isFalse);
      expect(c.serverEpoch, isNotNull);
    });
    test('operator phone', () {
      final c = Capabilities.tryParse(body('capabilities_operator_phone'))!;
      expect(c.role, 'operator');
      expect(c.serviceActions && c.backupRun, isTrue);
    });
    test('a read-only phone of an admin can only look', () {
      final c = Capabilities.tryParse(body('capabilities_readonly_phone'))!;
      expect(c.role, 'admin');
      expect(c.effectiveRole, 'viewer');
      expect(c.view, isTrue);
      expect(c.canChangeAnything, isFalse);
    });
    test('viewer phone', () {
      expect(Capabilities.tryParse(body('capabilities_viewer_phone'))!.canChangeAnything, isFalse);
    });
    test('no feature is offered before the panel has it', () {
      final c = Capabilities.tryParse(body('capabilities_admin_phone'))!;
      expect(c.feature('notifications'), isTrue); // since panel 6.5.0
      expect(c.feature('metrics_history'), isTrue); // since panel 6.6.0
      for (final f in ['backups', 'audit', 'maintenance']) {
        expect(c.feature(f), isFalse, reason: f);
      }
      expect(c.feature('something_new'), isFalse);
    });
    test('tolerates extra and missing fields', () {
      final j = jsonDecode(jsonEncode(body('capabilities_admin_phone'))) as Map<String, dynamic>;
      (j['data'] as Map)['brand_new_field'] = {'x': 1};
      ((j['data'] as Map)['capabilities'] as Map).remove('backup_run');
      (j['data'] as Map).remove('features');
      final c = Capabilities.tryParse(j)!;
      expect(c.backupRun, isFalse); // missing means no
      expect(c.serviceActions, isTrue);
      expect(c.features, isEmpty);
    });
    test('refuses answers that are not success envelopes', () {
      expect(Capabilities.tryParse(body('error_401')), isNull);
      expect(Capabilities.tryParse(body('legacy_404')), isNull);
      expect(Capabilities.tryParse('text'), isNull);
      expect(Capabilities.tryParse({'ok': true}), isNull);
    });
  });

  group('errors from a real panel', () {
    test('401 in the v1 envelope', () {
      expect(errorMessage(body('error_401')), 'Not logged in');
      expect(errorCode(body('error_401')), 'unauthorized');
      expect(fixture('error_401')['status'], 401);
      expect(fixture('error_401')['request_id_header'], (body('error_401') as Map)['request_id']);
    });
    test('an account removed while the phone stays paired is a clean 401', () {
      expect(fixture('error_account_removed')['status'], 401);
      expect(errorMessage(body('error_account_removed')), isNotEmpty);
    });
    test('plain shape from routing-level answers (and from panels older than 6.4.0)', () {
      expect(errorMessage(body('legacy_404')), 'Not Found');
      expect(errorCode(body('legacy_404')), isNull);
      expect(errorMessage(body('legacy_405')), 'Method Not Allowed');
    });
    test('unreadable bodies give no message', () {
      expect(errorMessage(null), isNull);
      expect(errorMessage('x'), isNull);
      expect(errorMessage({'error': 5}), isNull);
    });
  });

  group('a panel older than 6.4.0', () {
    test('legacy capabilities follow the role like before', () {
      expect(Capabilities.legacy(role: 'admin', readOnly: false).serviceActions, isTrue);
      expect(Capabilities.legacy(role: 'operator', readOnly: false).updatesRun, isTrue);
      expect(Capabilities.legacy(role: 'viewer', readOnly: false).canChangeAnything, isFalse);
      expect(Capabilities.legacy(role: 'admin', readOnly: true).canChangeAnything, isFalse);
      expect(Capabilities.legacy(role: 'admin', readOnly: false).legacy, isTrue);
    });
  });

  group('partial data from the existing summary endpoint', () {
    test('parses without throwing when parts are missing', () {
      final s = Summary.fromJson(Map<String, dynamic>.from(body('summary_partial') as Map));
      expect(s.hostname, isNotEmpty);
    });
  });

  group('versions', () {
    test('versionAtLeast', () {
      expect(versionAtLeast('0.6.0', '0.6.0'), isTrue);
      expect(versionAtLeast('0.10.0', '0.9.9'), isTrue);
      expect(versionAtLeast('0.5.9', '0.6.0'), isFalse);
      expect(versionAtLeast('1.0.0', '0.6.0'), isTrue);
      expect(versionAtLeast('0.6.0', ''), isTrue); // unreadable never locks the app out
      expect(versionAtLeast('0.6.0', 'garbage'), isTrue);
    });
    test('appVersion matches pubspec.yaml', () {
      final line = File('pubspec.yaml').readAsLinesSync().firstWhere((l) => l.startsWith('version:'));
      expect(line.split(':')[1].trim().split('+')[0], appVersion);
    });
  });
}
