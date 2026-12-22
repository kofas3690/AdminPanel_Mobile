import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/models.dart';

/// 0.74.3: an item under "Needs attention" on Home opens the screen where it is dealt with.
void main() {
  test('each web page an alert names leads to the app screen for it', () {
    expect(alertScreen('/storage.html'), 'freespace');
    expect(alertScreen('/usage.html'), 'freespace');
    expect(alertScreen('/storage.html#health'), 'disks');
    expect(alertScreen('/units.html'), 'services');
    expect(alertScreen('/updates.html'), 'updates');
    expect(alertScreen('/clock.html'), 'clock');
    expect(alertScreen('/backups.html'), 'backups');
    expect(alertScreen('/containers.html'), 'containers');
    expect(alertScreen('/container.html?id=abc123'), 'containers');
    expect(alertScreen('/approvals.html'), 'approvals');
    expect(alertScreen('/hangguard.html'), 'hangguard');
    expect(alertScreen('/uptime.html'), 'uptime');
    expect(alertScreen('/dashboard.html?rng=6h&focus=web#ccpu'), 'performance');
  });

  test('a page the app has no screen for, or none at all (an older panel), gives none: the Alerts tab is used', () {
    expect(alertScreen('/certs.html'), '');
    expect(alertScreen('/fleet.html'), '');
    expect(alertScreen(''), '');
    expect(alertScreen('https://example.com/updates.html'), '');
  });

  test('the summary carries the link, and copes without it', () {
    final s = Summary.fromJson({
      'hostname': 'vm', 'alerts': {'critical': 0, 'warning': 2, 'top': [
        {'severity': 'warning', 'title': 'A newer image', 'detail': 'Recreate it', 'link': '/containers.html'},
        {'severity': 'warning', 'title': 'Old panel', 'detail': ''},
        {'severity': 'warning', 'title': 'Odd', 'link': 42},
      ]},
    });
    expect(s.alerts.map((a) => a.link).toList(), ['/containers.html', '', '']);
  });
}
