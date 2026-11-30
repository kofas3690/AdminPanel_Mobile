import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/panel_update.dart';

/// Is a newer AdminPanel out? (panel 6.51.0, app 0.39.0): answers from the panel's own code, and what the card says.
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];
Map<String, Object?> env(Map<String, Object?> data) => {'ok': true, 'data': data};

void main() {
  test('a newer version from the APT repository (a real 6.51.0 answer)', () {
    final u = PanelUpdate.tryParse(body('panel_update_newer'))!;
    expect(u.newer, isTrue);
    expect(u.latest, '6.52.0');
    expect(u.current, '6.50.0');
    expect(u.source, 'apt');
    expect(u.how, startsWith('sudo apt update && sudo apt upgrade'));
    expect(u.url, startsWith(panelReleasesUrl));
    expect(u.headline, 'AdminPanel 6.52.0 is available');
    expect(u.detail, contains('Install updates above includes it'));
  });

  test('up to date (a real answer): nothing to show', () {
    final u = PanelUpdate.tryParse(body('panel_update'))!;
    expect(u.newer, isFalse);
    expect(u.detail, isEmpty);
  });

  test('from GitHub: run the command on the server', () {
    final u = PanelUpdate.tryParse(env({'current': '6.50.0', 'latest': '6.51.0', 'newer': true, 'source': 'github',
        'url': '$panelReleasesUrl/tag/v6.51.0', 'how': 'curl -fLO x\nsudo apt install ./adminpanel_6.51.0_all.deb', 'checked': 1}))!;
    expect(u.newer, isTrue);
    expect(u.detail, contains('Run the command below on the server'));
  });

  test('anything odd is left out', () {
    final u = PanelUpdate.tryParse(env({'current': '6.50.0; rm', 'latest': 'v6.51', 'newer': true, 'source': 'ftp',
        'url': 'https://evil.example/x', 'how': 'x' * 700, 'checked': 'soon'}))!;
    expect(u.newer, isFalse, reason: 'no valid version, so nothing is announced');
    expect(u.current, isEmpty);
    expect(u.source, isEmpty);
    expect(u.url, isEmpty, reason: 'only this project\'s release pages are opened');
    expect(u.how, isEmpty);
    expect(u.checked, isNull);
    final v = PanelUpdate.tryParse(env({'latest': '6.51.0', 'newer': true, 'url': '$panelReleasesUrl/../../evil'}))!;
    expect(v.url, isEmpty);
  });

  test('not an answer at all', () {
    expect(PanelUpdate.tryParse(null), isNull);
    expect(PanelUpdate.tryParse({'ok': false}), isNull);
  });

  test('the Updates screen shows the card only for a newer version, and an older panel shows nothing', () {
    final src = File('lib/updates_page.dart').readAsStringSync();
    expect(src, contains('if (pu != null && pu!.newer) _panelUpdateCard(context, pu!)'));
    expect(src, contains('an older panel has no such call: show nothing'));
  });

  group('servers behind (app 0.40.0)', () {
    PanelUpdate u(String cur, [String latest = '']) => PanelUpdate(current: cur, latest: latest, newer: latest.isNotEmpty);
    test('versions compare as numbers', () {
      expect(comparePanelVersions('6.10.0', '6.9.9'), 1);
      expect(comparePanelVersions('6.52.1', '6.52.1'), 0);
      expect(comparePanelVersions('6.49.1', '6.52.0'), -1);
      expect(comparePanelVersions('junk', '6.0.0'), -1);
    });
    test('the newest is what any server runs or knows is out', () {
      expect(newestPanel([u('6.51.0'), u('6.52.0'), null, u('6.49.1')]), '6.52.0');
      expect(newestPanel([u('6.51.0', '6.53.0'), u('6.52.0')]), '6.53.0');
      expect(newestPanel([null, u('')]), '');
    });
    test('behind only with a known version that is older', () {
      expect(panelBehind(u('6.49.1'), '6.52.0'), isTrue);
      expect(panelBehind(u('6.52.0'), '6.52.0'), isFalse);
      expect(panelBehind(u(''), '6.52.0'), isFalse);
      expect(panelBehind(null, '6.52.0'), isFalse);
      expect(panelBehind(u('6.49.1'), ''), isFalse);
    });
    test('a real answer from the panel', () {
      final real = PanelUpdate.tryParse(body('panel_update_newer'))!;
      expect(newestPanel([real]), '6.52.0');
      expect(panelBehind(real, newestPanel([real])), isTrue, reason: 'it runs 6.50.0 and knows 6.52.0 is out');
    });
  });

  test('the Fleet overview shows the version and the behind note', () {
    final src = File('lib/fleet_page.dart').readAsStringSync();
    expect(src, contains("an older AdminPanel than \$newest"));
    expect(src, contains("'AdminPanel \${e.update!.current} - behind \$newest'"));
    // the version is asked with a time limit (app 0.48.0: through opt(), together with the schedule and the clock)
    final f = File('lib/fleet.dart').readAsStringSync();
    expect(f, contains('opt(c.panelUpdate())'));
    expect(f, contains('f.timeout(const Duration(seconds: 8))'));
  });
}
