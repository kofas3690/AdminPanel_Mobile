import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/models.dart';

Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];
AppEvent ev(int n, String sev, {String title = 't'}) => AppEvent(id: 'evt_${n.toString().padLeft(6, '0')}', type: 'x', severity: sev, title: title);

void main() {
  group('alert list from a real panel', () {
    final page = NotificationPage.tryParse(body('notifications_list'))!;
    test('parses events newest first with deep links', () {
      expect(page.items.map((e) => e.type), ['backup_failed', 'disk_high', 'service_failed']);
      final svc = page.items.last;
      expect(svc.id, 'evt_000001');
      expect(svc.seq, 1);
      expect(svc.critical, isTrue);
      expect(svc.read, isFalse);
      expect(svc.screen, 'service');
      expect(svc.params['name'], 'nginx.service');
      expect(svc.targetName, 'nginx.service');
      expect(page.items.first.screen, 'backups');
    });
    test('carries the counts for the badge', () {
      expect(page.counts.unread, 3);
      expect(page.counts.unreadCritical, 2);
      expect(page.latestSeq, 3);
      expect(page.nextCursor, isNull);
    });
    test('an empty log', () {
      final e = NotificationPage.tryParse(body('notifications_empty'))!;
      expect(e.items, isEmpty);
      expect(e.counts.unread, 0);
    });
    test('mark all read answer is counts only', () {
      final c = NotifyCounts.tryParse(body('notifications_read_all'))!;
      expect(c.unread, 0);
      expect(c.unreadCritical, 0);
    });
    test('tolerates unknown types and missing optional fields', () {
      final j = {'ok': true, 'data': {'items': [{'id': 'evt_000009', 'title': 'Something new', 'brand_new': 1}, {'bad': true}], 'next_cursor': 'evt_000009'}};
      final p = NotificationPage.tryParse(j)!;
      expect(p.items.length, 1);
      expect(p.items.first.severity, 'info');
      expect(p.items.first.screen, isNull);
      expect(p.nextCursor, 'evt_000009');
    });
    test('refuses errors and text', () {
      expect(NotificationPage.tryParse(body('error_401')), isNull);
      expect(NotificationPage.tryParse('x'), isNull);
      expect(NotifyCounts.tryParse(null), isNull);
    });
  });

  group('registration from a real panel', () {
    test('registered phone', () {
      final d = DeviceReg.tryParse(body('device_registered'))!;
      expect(d.registered, isTrue);
      expect(d.provider, 'poll');
      expect(d.generation, 1);
      expect(d.pollSeconds, 900);
      expect(d.providers, ['poll', 'unifiedpush']);
    });
    test('preferences', () {
      final d = DeviceReg.tryParse(body('preferences'))!;
      expect(d.minSeverity, 'warning');
    });
    test('unsupported provider and revoked token are clean errors', () {
      expect(errorMessage(body('error_provider_unsupported')), contains('poll'));
      expect(errorCode(body('error_provider_unsupported')), 'bad_request');
      expect(errorCode(body('error_revoked_401')), 'unauthorized');
    });
  });

  group('notification text', () {
    test('few events get one notification each, titles only', () {
      final n = composeNotes([ev(4, 'critical', title: 'nginx.service has failed'), ev(5, 'ok', title: 'nginx.service is running again')]);
      expect(n.length, 2);
      expect(n[0].id, 4);
      expect(n[0].title, 'nginx.service has failed');
      expect(n[0].body, 'Critical');
      expect(n[1].body, 'Back to normal');
    });
    test('many events fold into one summary', () {
      final n = composeNotes([ev(1, 'critical'), ev(2, 'warning'), ev(3, 'warning'), ev(4, 'critical')]);
      expect(n.length, 1);
      expect(n.single.title, '4 new alerts');
      expect(n.single.body, '2 critical. Tap to open.');
      expect(composeNotes([ev(1, 'warning'), ev(2, 'info'), ev(3, 'info'), ev(4, 'info')]).single.body, 'Tap to open.');
    });
    test('nothing new, nothing shown', () => expect(composeNotes(const []), isEmpty));
  });

  group('where the background check continues', () {
    NotificationPage pg(List<AppEvent> items, String? next, int latest) => NotificationPage(items, next, NotifyCounts(0, 0, latest));
    test('more to fetch: continue after the last one given', () => expect(nextSeen(pg([ev(6, 'info'), ev(7, 'info')], 'evt_000007', 20), 5), 7));
    test('caught up: jump to the newest id', () => expect(nextSeen(pg([ev(6, 'info')], null, 9), 5), 9));
    test('nothing matched our filter: still move on', () => expect(nextSeen(pg(const [], null, 12), 5), 12));
    test('never moves backwards', () => expect(nextSeen(pg(const [], null, 3), 5), 5));
  });
}
