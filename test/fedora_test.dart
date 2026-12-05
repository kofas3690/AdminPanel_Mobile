import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/api.dart';
import 'package:adminpanel_mobile/apt_busy.dart';
import 'package:adminpanel_mobile/models.dart';

/// Servers on Fedora and the RHEL family (panel 7.3.1, contract section 41; app 0.56.0): the package tool from
/// /capabilities, and the busy box naming dnf. Answers produced by the panel's own code (test/fixtures/README.md).
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];
Map<String, dynamic> env(Map<String, dynamic> data) => {'ok': true, 'data': data};

void main() {
  test('capabilities from a Fedora server name dnf', () {
    final c = Capabilities.tryParse(body('capabilities_fedora_731'))!;
    expect(c.packageTool, 'dnf');
    expect(c.role, 'admin');
  });

  test('an older panel, or an odd value, means apt', () {
    expect(Capabilities.tryParse(env({'capabilities': {'view': true}}))!.packageTool, 'apt');
    expect(Capabilities.tryParse(env({'system': {'package_tool': 'pacman'}}))!.packageTool, 'apt');
    expect(Capabilities.tryParse(env({'system': 'dnf'}))!.packageTool, 'apt');
    expect(Capabilities.tryParse(env({'system': {'family': 'fedora', 'package_tool': 'dnf'}}))!.packageTool, 'dnf');
  });

  test('a client knows apt until it has asked', () {
    final p = PanelClient('192.0.2.1:8443', 'AA:BB');
    expect(p.packageTool, 'apt');
  });

  test('dnf waiting for an answer, holding the rpm database', () {
    final b = AptBusy.tryParse(body('apt_busy_fedora_731'))!;
    expect(b.tool, 'dnf');
    expect(b.free, isFalse);
    expect(b.headline, 'Another program is using dnf');
    final x = b.others.single;
    expect(x.kind, 'waiting');
    expect(x.title, 'dnf in terminal pts/1');
    expect(x.detail, 'process 811, as root, started by kofi, for 40 min, holds the rpm database lock');
  });

  test('free, on each tool', () {
    expect(AptBusy.tryParse(env({'free': true, 'busy': [], 'tool': 'dnf'}))!.headline, 'dnf is free');
    expect(AptBusy.tryParse(env({'free': true, 'busy': []}))!.headline, 'apt is free');
    expect(AptBusy.tryParse(env({'free': true, 'busy': [], 'tool': 'yum'}))!.headline, 'apt is free');
  });
}
