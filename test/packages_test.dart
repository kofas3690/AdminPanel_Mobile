import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/models.dart';
import 'package:adminpanel_mobile/packages.dart';

/// Answers produced by the panel's own 6.47.0 route code over a stand-in for apt (test/fixtures/README.md).
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];
Map<String, dynamic> env(Map<String, dynamic> data) => {'ok': true, 'data': data};

void main() {
  test('search results from a real panel', () {
    final s = PackageSearch.tryParse(body('packages_search_647'))!;
    expect(s.results.map((p) => p.name).toList(), ['btop', 'htop']);
    expect(s.results[0].installed, isFalse);
    expect(s.results[1].installed, isTrue);
    expect(s.results[1].version, '3.3.0-4');
    expect(s.results[1].summary, 'interactive processes viewer');
    expect(s.capped, isFalse);
  });

  test('the plan from apt\'s dry run, in plain words', () {
    final p = PackagePlan.tryParse(body('packages_plan_647'))!;
    expect(p.install, isTrue);
    expect(p.name, 'btop');
    expect(p.add, ['libnl-3-200', 'btop']);
    expect(p.remove, isEmpty);
    expect(p.impacts.first, 'Installs btop and 1 package it needs: libnl-3-200.');
    expect(p.impacts, contains('After this operation, 1,024 kB of additional disk space will be used.'));
    expect(p.impacts.last, 'The panel records who did this.');
    final r = PackagePlan.tryParse(env({'action': 'remove', 'name': 'nginx-extras', 'remove': ['nginx-extras', 'libnginx-mod-a', 'libnginx-mod-b'], 'add': []}))!;
    expect(r.impacts.first, 'Removes nginx-extras and 2 packages that depend on it: libnginx-mod-a, libnginx-mod-b.');
    final one = PackagePlan.tryParse(env({'action': 'install', 'name': 'jq', 'add': ['jq']}))!;
    expect(one.impacts.first, 'Installs jq.');
  });

  test('the change answer names its job', () {
    final d = envelopeData(body('packages_run_647'))!;
    expect(d['id'], '1700000001');
    expect(d['job'], '/api/updates/job');
  });

  test('the capability', () {
    final c = Capabilities.tryParse(body('capabilities_packages_647'))!;
    expect(c.feature('packages'), isTrue);
    expect(c.packagesChange, isFalse); // off until switched on in the web panel
    final on = Capabilities.tryParse({'ok': true, 'data': {'api_version': 1, 'capabilities': {'view': true, 'packages_change': true}, 'features': {'packages': true}}})!;
    expect(on.packagesChange, isTrue);
    final old = Capabilities.tryParse({'ok': true, 'data': {'api_version': 1, 'capabilities': {'view': true}, 'features': {}}})!;
    expect(old.feature('packages'), isFalse); // a panel before 6.47.0: no Software entry
    expect(old.packagesChange, isFalse);
  });

  test('odd answers are tolerated, not invented', () {
    expect(PackageSearch.tryParse('x'), isNull);
    expect(PackageSearch.tryParse(env({})), isNull);
    final s = PackageSearch.tryParse(env({'results': [
      {'name': 'ok-pkg', 'summary': 5, 'installed': 'yes'},
      {'name': 'Bad Name'}, // not a package name: dropped
      {'name': 'x'}, // too short: dropped
      'junk',
      for (var i = 0; i < 100; i++) {'name': 'pkg$i'},
    ]}))!;
    expect(s.results.first.name, 'ok-pkg');
    expect(s.results.first.summary, '');
    expect(s.results.first.installed, isFalse);
    expect(s.results.length, packageMaxResults);
    expect(PackagePlan.tryParse(env({'action': 'purge', 'name': 'btop'})), isNull);
    expect(PackagePlan.tryParse(env({'action': 'install', 'name': 'rm -rf'})), isNull);
    final p = PackagePlan.tryParse(env({'action': 'install', 'name': 'btop', 'add': ['btop', 'Bad Name', 7]}))!;
    expect(p.add, ['btop']);
  });

  test('search terms and names are checked before anything is sent', () {
    expect(packageTermRe.hasMatch('htop'), isTrue);
    expect(packageTermRe.hasMatch('image editor'), isTrue);
    expect(packageTermRe.hasMatch('a'), isFalse);
    expect(packageTermRe.hasMatch('x;rm'), isFalse);
    expect(packageNameRe.hasMatch('libnl-3-200'), isTrue);
    expect(packageNameRe.hasMatch('g++'), isTrue);
    expect(packageNameRe.hasMatch('Htop'), isFalse);
  });
}
