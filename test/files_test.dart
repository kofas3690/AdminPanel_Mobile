import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:adminpanel_mobile/api.dart';
import 'package:adminpanel_mobile/device_auth.dart';
import 'package:adminpanel_mobile/files.dart';
import 'package:adminpanel_mobile/files_login.dart';
import 'package:adminpanel_mobile/files_page.dart';
import 'package:adminpanel_mobile/files_text_page.dart';
import 'package:adminpanel_mobile/files_versions_page.dart';
import 'package:adminpanel_mobile/models.dart';
import 'package:adminpanel_mobile/safety.dart';
import 'package:adminpanel_mobile/store.dart';
import 'package:adminpanel_mobile/ui.dart';

/// The File manager (panel 7.9.129, app 0.76.26). The fixtures are the panel's own answers (tests/test_phone_files.py).
Map<String, dynamic> fixture(String name) => jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map<String, dynamic>;
Object? body(String name) => fixture(name)['body'];
Map<String, dynamic> env(Map<String, dynamic> data) => {'ok': true, 'data': data};

class MemKv implements KeyValue {
  final Map<String, String> m = {};
  @override
  Future<Map<String, String>> readAll() async => {...m};
  @override
  Future<String?> read(String key) async => m[key];
  @override
  Future<void> write(String key, String value) async => m[key] = value;
  @override
  Future<void> delete(String key) async => m.remove(key);
}

class FakeAuth implements DeviceAuth {
  AuthOutcome answer = const AuthOutcome.ok();
  final List<String> reasons = [];
  @override
  Future<AuthOutcome> check(String reason) async {
    reasons.add(reason);
    return answer;
  }
}

/// A server with two folders and two files.
class FakePanel extends PanelClient {
  FakePanel() : super('192.0.2.1:8443', 'AA');
  bool connected = false, sudo = false;
  final List<String> calls = [];
  final Map<String, String> files = {'/home/kofi/notes.txt': 'one\ntwo\n'};
  FileSaved? nextSave;

  void _need() {
    if (!connected) throw const ApiError(409, 'Not connected as that account. Connect again.');
  }

  @override
  Future<List<FileAccount>> fileAccounts() async => [if (connected) const FileAccount('kofi', '/home/kofi')];
  @override
  Future<FileAccount> fileConnect(String account, String password) async {
    calls.add('connect $account');
    if (password != 'right') throw const ApiError(403, 'Wrong user name or password. 2 tries left.');
    connected = true;
    return FileAccount(account, '/home/$account');
  }
  @override
  Future<void> fileSudo(String account, bool on, {String password = ''}) async {
    _need();
    calls.add('sudo $on $password');
    sudo = on;
  }
  @override
  Future<FileList> fileList(String account, String path, {String q = ''}) async {
    _need();
    calls.add('list $path');
    return FileList(path: path, sudo: sudo, free: 5 << 30, count: 3, items: path == '/home/kofi'
        ? [const FileItem(name: 'app', type: 'dir'), const FileItem(name: '.ssh', type: 'dir'), for (final f in files.keys) FileItem(name: nameOf(f), type: 'file', size: 8, mtime: 1798700000)]
        : const []);
  }
  @override
  Future<FileText> fileRead(String account, String path) async => FileText(files[path]!, 'v1');
  @override
  Future<FileSaved> fileWrite(String account, String path, String text, String version, {bool force = false}) async {
    calls.add('write $version${force ? ' force' : ''}');
    final n = nextSave;
    if (n != null && !force) return n;
    files[path] = text;
    return const FileSaved(saved: true, kept: true, version: 'v2');
  }
  @override
  Future<BinPut> fileBinPut(String account, List<String> paths, String key) async {
    calls.add('bin ${paths.single}');
    files.remove(paths.single);
    return BinPut([BinItem(store: 'yours', bin: '/b', name: 'n', path: paths.single)], const []);
  }
  @override
  Future<BinRestored> fileBinRestore(String account, List<BinItem> items, bool rename, String key) async {
    files[items.single.path] = 'one\ntwo\n';
    return BinRestored([items.single.path], '', false);
  }
}

void main() {
  test('a folder (a real answer)', () {
    final l = FileList.tryParse(body('files_list_79129'))!;
    expect(l.path, startsWith('/home/'));
    expect(l.items.first.name, 'alpha');
    expect(l.items.first.isDir, isTrue);
    final conf = l.items.firstWhere((i) => i.name == 'conf');
    expect(conf.isDir && conf.isLink, isTrue);
    expect(conf.target, '/etc');
    expect(l.items.any((i) => i.hidden), isTrue);
    expect(l.free, greaterThan(0));
    expect(l.more, isFalse);
    expect(FileList.tryParse(env({'items': 'x'})), isNull);
    expect(FileList.tryParse(env({'path': '/', 'items': [3, {'name': ''}, {'name': 'a', 'size': 'big'}]}))!.items.single.size, 0);
  });

  test('reading and saving (real answers)', () {
    final f = FileText.tryParse(body('files_read_79129'))!;
    expect(f.text, 'one\ntwo\nthree\n');
    expect(f.version, isNotEmpty);
    expect(fixture('files_too_large_79129')['status'], 413);
    final s = FileSaved.tryParse(body('files_write_79129'))!;
    expect(s.saved && s.kept, isTrue);
    expect(s.reload, '');
    final c = FileSaved.tryParse(body('files_check_79129'))!;
    expect(c.saved || c.force, isFalse);
    expect(c.check, 'visudo -c');
    expect(c.output, contains('syntax error'));
    expect(fixture('files_write_changed_79129')['status'], 409);
    expect(FileSaved.tryParse(env({'saved': true, 'version': 'x', 'reload': {'name': 'nginx', 'what': 'reload'}}))!.reload, 'nginx');
  });

  test('versions and what changed (real answers)', () {
    final v = FileVersion.listFrom(body('files_versions_79129'))!;
    expect(v.single.system, isFalse);
    expect(v.single.size, 14);
    final d = FileDiff.tryParse(body('files_diff_79129'))!;
    expect(d.lines, [(' ', 'one'), ('-', 'two'), ('+', '2'), (' ', 'three'), ('+', 'four')]);
    expect((d.added, d.removed, d.same), (2, 1, false));
  });

  test('the recycle bin (real answers)', () {
    final b = BinList.tryParse(body('files_bin_79129'))!;
    expect(b.items.length, 2);
    expect(b.days, 30);
    expect(b.items.first.ref.keys, ['store', 'bin', 'name']);
    final p = BinPut.tryParse(body('files_bin_put_79129'))!;
    expect(p.moved.length, 2);
    expect(p.moved.first.store, 'yours');
    expect(p.failed, isEmpty);
    final r = BinRestored.tryParse(body('files_bin_there_79129'))!;
    expect(r.restored, isEmpty);
    expect(r.there, isTrue);
  });

  test('connecting (real answers)', () {
    expect(FileAccount.fromConnect(body('files_connect_79129'))!.home, startsWith('/home/'));
    expect(fixture('files_wrong_password_79129')['status'], 403);
    final e = ApiError(fixture('files_not_connected_79129')['status'] as int, errorMessage(body('files_not_connected_79129'))!);
    expect(needsConnect(e), isTrue);
    expect(needsConnect(ApiError(409, errorMessage(body('files_write_changed_79129'))!)), isFalse);
  });

  test('paths and names', () {
    expect(joinPath('/', 'etc'), '/etc');
    expect(joinPath('/home/kofi', 'a b'), '/home/kofi/a b');
    expect([parentOf('/home/kofi'), parentOf('/home'), parentOf('/')], ['/home', '/', '/']);
    expect(crumbsOf('/home/kofi'), [('/', '/'), ('home', '/home'), ('kofi', '/home/kofi')]);
    expect(crumbsOf('/'), [('/', '/')]);
    expect(nameProblem('ok.txt'), isNull);
    for (final bad in ['', ' ', '.', '..', 'a/b']) {
      expect(nameProblem(bad), isNotNull, reason: bad);
    }
  });

  test('the remembered password: always behind the phone\'s own check, and gone with the server', () async {
    final kv = MemKv(), auth = FakeAuth();
    final store = PairingStore(kv: kv);
    final login = FilesLogin(store: store, safety: Safety(store, auth: auth), serverId: 's1');
    expect(await login.account(), isNull);
    auth.answer = const AuthOutcome(AuthResult.unavailable, 'This phone has no screen lock.');
    expect(await login.remember('kofi', 'right'), contains('no screen lock'));
    expect(kv.m.keys.where((k) => k.startsWith('files_login')), isEmpty);
    auth.answer = const AuthOutcome.ok();
    expect(await login.remember('kofi', 'right'), isNull);
    expect(await login.account(), 'kofi');
    auth.answer = const AuthOutcome(AuthResult.cancelled);
    expect((await login.password('kofi', 'x')).$1, isNull);
    auth.answer = const AuthOutcome.ok();
    expect((await login.password('kofi', 'x')).$1, 'right');
    expect((await login.password('other', 'x')).$1, isNull);
    await store.deleteProfile('s1');
    expect(await login.account(), isNull);
  });

  Widget app(Widget home) => MaterialApp(theme: buildTheme(AppColors.light, Brightness.light), home: home);

  Future<(FakePanel, FakeAuth, FilesLogin)> open(WidgetTester t, {bool connected = false, bool remembered = false}) async {
    final kv = MemKv()..m['safety_auth'] = '0';
    final auth = FakeAuth(), store = PairingStore(kv: kv);
    final safety = Safety(store, auth: auth);
    await safety.load();
    final login = FilesLogin(store: store, safety: safety, serverId: 's1');
    if (remembered) await login.remember('kofi', 'right');
    auth.reasons.clear();
    final p = FakePanel()..connected = connected;
    await t.pumpWidget(app(FilesPage(client: p, serverName: 'Web', login: login, onRevoked: () async {},
        guard: Guard(safety: safety, serverName: 'Web', hostname: 'web', fresh: () async => null))));
    await t.pumpAndSettle();
    return (p, auth, login);
  }

  testWidgets('connect with a password, a wrong one first', (t) async {
    final (p, auth, _) = await open(t);
    expect(find.text('Connect to a Linux account'), findsOneWidget);
    await t.enterText(find.byType(TextField).at(0), 'kofi');
    await t.enterText(find.byType(TextField).at(1), 'wrong');
    await t.ensureVisible(find.text('Connect'));
    await t.tap(find.text('Connect'));
    await t.pumpAndSettle();
    expect(find.textContaining('2 tries left'), findsOneWidget);
    await t.enterText(find.byType(TextField).at(1), 'right');
    await t.ensureVisible(find.text('Connect'));
    await t.tap(find.text('Connect'));
    await t.pumpAndSettle();
    expect(find.text('notes.txt'), findsOneWidget);
    expect(find.text('.ssh'), findsNothing); // hidden until asked for
    expect(auth.reasons, isEmpty);
    expect(t.takeException(), isNull);
    p.close();
  });

  testWidgets('the remembered account, then sudo, both with the fingerprint', (t) async {
    final (p, auth, _) = await open(t, remembered: true);
    expect(find.text('Connect as kofi'), findsOneWidget);
    await t.tap(find.text('Use fingerprint or screen lock'));
    await t.pumpAndSettle();
    expect(auth.reasons.length, 1);
    expect(find.text('app'), findsOneWidget);
    await t.tap(find.byType(PopupMenuButton<String>));
    await t.pumpAndSettle();
    await t.tap(find.text('Use sudo'));
    await t.pumpAndSettle();
    expect(auth.reasons.length, 2);
    expect(p.calls, contains('sudo true right'));
    expect(find.textContaining('Using sudo'), findsOneWidget);
    expect(t.takeException(), isNull);
    p.close();
  });

  testWidgets('folders, the filter, and a connection that ended', (t) async {
    final (p, _, _) = await open(t, connected: true);
    await t.enterText(find.byType(TextField).first, 'NOTE');
    await t.pump();
    expect(find.text('app'), findsNothing);
    expect(find.text('notes.txt'), findsOneWidget);
    await t.enterText(find.byType(TextField).first, '');
    await t.pump();
    await t.tap(find.text('app'));
    await t.pumpAndSettle();
    expect(find.text('This folder is empty.'), findsOneWidget);
    await t.tap(find.text('kofi'));
    await t.pumpAndSettle();
    expect(find.text('notes.txt'), findsOneWidget);
    p.connected = false;
    await t.tap(find.text('app'));
    await t.pumpAndSettle();
    expect(find.textContaining('The connection has ended'), findsOneWidget);
    expect(find.text('Connect to a Linux account'), findsOneWidget);
    expect(t.takeException(), isNull);
    p.close();
  });

  testWidgets('to the recycle bin, and Undo', (t) async {
    final (p, _, _) = await open(t, connected: true);
    await t.longPress(find.text('notes.txt'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Move to the recycle bin'));
    await t.tap(find.text('Move to the recycle bin'));
    await t.pumpAndSettle();
    expect(p.calls, contains('bin /home/kofi/notes.txt'));
    expect(find.text('notes.txt'), findsNothing);
    await t.tap(find.text('Undo'));
    await t.pumpAndSettle();
    expect(find.text('notes.txt'), findsOneWidget);
    expect(t.takeException(), isNull);
    p.close();
  });

  testWidgets('edit a file; a check that stops the save, then Save anyway', (t) async {
    final (p, _, _) = await open(t, connected: true);
    await t.tap(find.text('notes.txt'));
    await t.pumpAndSettle();
    expect(find.text('two'), findsOneWidget);
    await t.tap(find.text('Edit'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'one\n2\n');
    p.nextSave = const FileSaved(saved: false, check: 'nginx -t', output: 'unexpected end of file', message: 'Not saved: nginx -t found a problem.', force: true);
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(find.text('unexpected end of file'), findsOneWidget);
    await t.tap(find.text('Back to the text'));
    await t.pumpAndSettle();
    expect(p.files['/home/kofi/notes.txt'], 'one\ntwo\n');
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    await t.tap(find.text('Save anyway'));
    await t.pumpAndSettle();
    expect(p.calls.last, 'write v1 force');
    expect(p.files['/home/kofi/notes.txt'], 'one\n2\n');
    expect(find.text('Edit'), findsOneWidget);
    expect(t.takeException(), isNull);
    p.close();
  });

  testWidgets('text line by line, and what changed', (t) async {
    await t.pumpWidget(app(const Scaffold(body: TextLines(text: 'a\n\nb\n'))));
    expect(find.text('3'), findsOneWidget);
    expect(find.text('b'), findsOneWidget);
    await t.pumpWidget(app(const Scaffold(body: TextLines(text: ''))));
    expect(find.text('This file is empty.'), findsOneWidget);
    await t.pumpWidget(app(Scaffold(body: ListView(children: [DiffView(diff: FileDiff.tryParse(body('files_diff_79129'))!)]))));
    expect(find.text('- two'), findsOneWidget);
    expect(find.text('+ four'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  test('the capability and the feature; the dashboard shows Files only with both', () {
    final on = Capabilities.tryParse(env({'capabilities': {'view': true, 'files': true}, 'features': {'files': true}}))!;
    expect(on.files && on.feature('files'), isTrue);
    expect(Capabilities.tryParse(env({'capabilities': {'view': true}, 'features': {'files': true}}))!.files, isFalse);
    expect(File('lib/dashboard_page.dart').readAsStringSync(), contains("(caps?.feature('files') ?? false) && (caps?.files ?? false)"));
  });
}
