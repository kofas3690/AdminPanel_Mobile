import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/models.dart';
import 'package:adminpanel_mobile/snippets.dart';

/// Terminal snippets on the phone (panel 6.54.0, app 0.41.0): look and copy only. Answers from the panel's own code.
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];
Map<String, dynamic> env(Map<String, dynamic> data) => {'ok': true, 'data': data};

void main() {
  test('the snippets from a real panel', () {
    final l = parseSnippets(body('snippets'))!;
    expect([for (final s in l) s.name], ['Disk use', 'Nginx log']);
    expect(l[1].cmd, 'sudo tail -n 50 /var/log/nginx/error.log');
  });

  test('who may see them: an administrator on a full phone, not a read-only one', () {
    final full = Capabilities.tryParse(body('capabilities_snippets_654'))!;
    expect(full.snippets, isTrue);
    expect(full.feature('snippets'), isTrue);
    final ro = Capabilities.tryParse(body('capabilities_snippets_readonly_654'))!;
    expect(ro.snippets, isFalse);
  });

  test('odd entries are left out, never invented', () {
    final l = parseSnippets(env({'snippets': [
      {'id': 'a', 'name': 'ok', 'cmd': 'uptime'},
      {'id': 'b', 'name': 'two lines', 'cmd': 'echo a\nrm -rf /'},
      {'id': 'c', 'name': 'escape', 'cmd': 'printf "\x1b[2J"'},
      {'id': 'd', 'name': '', 'cmd': 'ls'},
      {'id': 'e', 'name': 'x' * 41, 'cmd': 'ls'},
      {'id': 'f', 'name': 'long', 'cmd': 'y' * 1001},
      {'id': 7, 'name': 'number id', 'cmd': 'ls'},
      'not a map',
    ]}))!;
    expect([for (final s in l) s.id], ['a']);
  });

  test('at most 30, and a bad answer is not an empty list', () {
    final many = parseSnippets(env({'snippets': [for (var i = 0; i < 40; i++) {'id': 'i$i', 'name': 'n$i', 'cmd': 'echo $i'}]}))!;
    expect(many.length, snippetsMax);
    expect(parseSnippets(env({'snippets': 'nope'})), isNull);
    expect(parseSnippets(null), isNull);
  });

  test('the screen only copies; nothing is sent to the panel from it', () {
    final src = File('lib/snippets_page.dart').readAsStringSync();
    expect(src, contains('Clipboard.setData(ClipboardData(text: s.cmd))'));
    expect(src.contains("'POST'") || src.contains('_send('), isFalse);
    expect(File('lib/dashboard_page.dart').readAsStringSync(), contains("caps?.feature('snippets') ?? false) && (caps?.snippets ?? false)"));
  });
}
