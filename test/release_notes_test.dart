import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/release_notes.dart';

/// Release notes (panel 6.60.0, app 0.44.0): a real answer from the panel's own code, and odd values.
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];
Map<String, dynamic> env(Map<String, dynamic> data) => {'ok': true, 'data': data};

void main() {
  test('a real answer: an apt-only version, then a GitHub one cut at 4000', () {
    final n = ReleaseNotes.tryParse(body('release_notes_660'))!;
    expect(n.current, '6.59.0');
    expect([for (final r in n.newer) r.version], ['6.61.0', '6.60.0']);
    expect(n.heading, 'What is new since 6.59.0 (2 versions)');
    final apt = n.newer.first;
    expect(apt.source, 'apt');
    expect(apt.sub, 'in apt; notes on the release page');
    expect(apt.body, 'apt offers this version. Its notes are on the release page.');
    expect(apt.url, 'https://github.com/kofas3690/AdminPanel/releases/tag/v6.61.0');
    final gh = n.newer[1];
    expect(gh.published, '2026-11-28');
    expect(gh.body, startsWith('### New: thing 0'));
    expect(gh.body, endsWith('(The rest is on the release page.)'));
    expect(n.thisTitle, 'Release notes on Software updates');
  });

  test('one version, and nothing newer', () {
    final one = ReleaseNotes.tryParse(env({'current': '6.59.0', 'newer': [{'version': '6.60.0', 'notes': 'x'}]}))!;
    expect(one.heading, 'What is new since 6.59.0');
    expect(one.newer.first.sub, '');
    expect(ReleaseNotes.tryParse(env({'current': '6.60.0', 'newer': []}))!.newer, isEmpty);
  });

  test('odd values are left out, never invented', () {
    expect(ReleaseNotes.tryParse(env({'current': '6.59.0'})), isNull);
    expect(ReleaseNotes.tryParse({'ok': false}), isNull);
    final n = ReleaseNotes.tryParse(env({'current': '6.59.0', 'github_off': true, 'newer': [
      {'version': 'v6.60.0'}, {'version': 6}, 'row',
      {'version': '6.60.0', 'url': 'https://evil.example/x', 'published': 'yesterday', 'notes': 5, 'source': 'other'},
      for (var i = 0; i < 9; i++) {'version': '6.7$i.0'},
    ]}))!;
    expect(n.newer.length, 5);
    final x = n.newer.first;
    expect(x.url, '');
    expect(x.published, '');
    expect(x.source, 'github');
    expect(x.body, 'No notes for this version.');
    expect(n.githubOff, isTrue);
  });
}
