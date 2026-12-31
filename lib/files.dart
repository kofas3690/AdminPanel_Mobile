import 'api.dart' show ApiError;
import 'models.dart';

/// The File manager on the phone (panel 7.9.129, contract section 60; app 0.76.26). The panel connects as a Linux account
/// and does everything with that account's rights; these are its answers, and the small rules the screens share.

/// A text file larger than this is looked at here, and edited on the web panel: a phone's text field gets slow.
const maxPhoneEdit = 100 * 1024;

int _int(Object? v) => v is num ? v.toInt() : 0;
String _str(Object? v) => v is String ? v : '';

/// The panel has no connection for this phone (or it ended): connect again. The panel's messages for it all end the same way.
bool needsConnect(ApiError e) => e.status == 409 && e.message.trimRight().endsWith('Connect again.');

String joinPath(String dir, String name) => dir == '/' ? '/$name' : '$dir/$name';

String parentOf(String path) {
  final i = path.lastIndexOf('/');
  return i <= 0 ? '/' : path.substring(0, i);
}

String nameOf(String path) => path == '/' ? '/' : path.substring(path.lastIndexOf('/') + 1);

/// ('/', '/'), ('home', '/home'), ('kofi', '/home/kofi') for /home/kofi.
List<(String, String)> crumbsOf(String path) {
  final out = <(String, String)>[('/', '/')];
  var at = '';
  for (final p in path.split('/')) {
    if (p.isEmpty) continue;
    at = '$at/$p';
    out.add((p, at));
  }
  return out;
}

/// Why a name can't be a file's, or null.
String? nameProblem(String name) {
  final n = name.trim();
  if (n.isEmpty) return 'Give it a name.';
  if (n == '.' || n == '..' || n.contains('/')) return 'A name can\'t hold a / or be only dots.';
  return null;
}

class FileAccount {
  final String user, home;
  final bool sudo;
  const FileAccount(this.user, this.home, {this.sudo = false});

  static List<FileAccount>? listFrom(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['accounts'] is! List) return null;
    return [
      for (final a in d['accounts'] as List)
        if (a is Map && _str(a['user']).isNotEmpty) FileAccount(_str(a['user']), _str(a['home']).startsWith('/') ? _str(a['home']) : '/', sudo: a['sudo'] == true),
    ];
  }

  static FileAccount? fromConnect(Object? json) {
    final d = envelopeData(json);
    if (d == null || _str(d['account']).isEmpty) return null;
    return FileAccount(_str(d['account']), _str(d['home']).startsWith('/') ? _str(d['home']) : '/');
  }
}

class FileItem {
  final String name, type, target, mode, owner, group;
  final bool linkDir;
  final int size, mtime;
  const FileItem({required this.name, required this.type, this.linkDir = false, this.target = '', this.size = 0, this.mtime = 0,
      this.mode = '', this.owner = '', this.group = ''});
  bool get isDir => type == 'dir' || linkDir;
  bool get isLink => type == 'link';
  bool get hidden => name.startsWith('.');
}

class FileList {
  final String path;
  final List<FileItem> items;
  final int count;
  final bool more, sudo;
  final int? free;
  const FileList({required this.path, required this.items, this.count = 0, this.more = false, this.sudo = false, this.free});

  static FileList? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['items'] is! List || !_str(d['path']).startsWith('/')) return null;
    final items = <FileItem>[];
    for (final i in d['items'] as List) {
      if (i is! Map || _str(i['name']).isEmpty) continue;
      items.add(FileItem(name: _str(i['name']), type: _str(i['type']), linkDir: i['link_dir'] == true, target: _str(i['target']),
          size: _int(i['size']), mtime: _int(i['mtime']), mode: _str(i['mode']), owner: _str(i['owner']), group: _str(i['group'])));
    }
    return FileList(path: _str(d['path']), items: items, count: _int(d['count']), more: d['more'] == true, sudo: d['sudo'] == true,
        free: d['free'] is num ? _int(d['free']) : null);
  }
}

class FileText {
  final String text, version;
  final String check; // the program that checks it when it is saved with sudo on, or ''
  const FileText(this.text, this.version, {this.check = ''});

  static FileText? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['text'] is! String || _str(d['version']).isEmpty) return null;
    return FileText(d['text'] as String, _str(d['version']), check: _str(d['check']));
  }
}

/// The end of a file that is too large to edit.
class FileTail {
  final String text;
  final int size, from;
  const FileTail(this.text, this.size, this.from);

  static FileTail? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['text'] is! String) return null;
    return FileTail(d['text'] as String, _int(d['size']), _int(d['from']));
  }
}

/// What became of a save: saved, or stopped by a check of the new text (then [force] says whether it may be saved anyway).
class FileSaved {
  final bool saved, kept, force;
  final String version, checked, note, reload; // reload: the service to reload ('nginx'), or ''
  final String check, output, message;
  const FileSaved({required this.saved, this.kept = false, this.force = false, this.version = '', this.checked = '', this.note = '', this.reload = '',
      this.check = '', this.output = '', this.message = ''});

  static FileSaved? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['saved'] is! bool) return null;
    final r = d['reload'];
    return FileSaved(saved: d['saved'] as bool, kept: d['kept'] == true, force: d['force'] == true, version: _str(d['version']),
        checked: _str(d['checked']), note: _str(d['note']), reload: r is Map ? _str(r['name']) : '',
        check: _str(d['check']), output: _str(d['output']), message: _str(d['message']));
  }
}

class FileReloaded {
  final bool ok;
  final String message, log;
  const FileReloaded(this.ok, this.message, this.log);

  static FileReloaded? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['ok'] is! bool) return null;
    return FileReloaded(d['ok'] as bool, _str(d['message']), _str(d['log']));
  }
}

class FileVersion {
  final String id;
  final int when, size;
  final bool system; // kept while sudo was on
  const FileVersion(this.id, this.when, this.size, {this.system = false});

  static List<FileVersion>? listFrom(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['copies'] is! List) return null;
    return [
      for (final c in d['copies'] as List)
        if (c is Map && _str(c['id']).isNotEmpty) FileVersion(_str(c['id']), _int(c['when']), _int(c['size']), system: c['where'] == 'system'),
    ];
  }
}

/// A kept version against the file now. Each line is (op, text): ' ' in both, '-' only then, '+' only now, '@' a gap.
class FileDiff {
  final bool same, more;
  final int added, removed;
  final List<(String, String)> lines;
  const FileDiff({required this.same, this.more = false, this.added = 0, this.removed = 0, this.lines = const []});

  static FileDiff? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['lines'] is! List) return null;
    final out = <(String, String)>[];
    for (final l in d['lines'] as List) {
      if (l is! List || l.length < 2 || l[0] is! String || l[1] is! String) continue;
      out.add((const [' ', '-', '+', '@'].contains(l[0]) ? l[0] as String : ' ', l[1] as String));
    }
    return FileDiff(same: d['same'] == true, more: d['more'] == true, added: _int(d['added']), removed: _int(d['removed']), lines: out);
  }
}

class BinItem {
  final String store, bin, name, path; // store, bin and name are the panel's way to find it again
  final int when, size, days;
  final bool dir;
  const BinItem({required this.store, required this.bin, required this.name, required this.path, this.when = 0, this.size = 0, this.days = 0, this.dir = false});
  Map<String, String> get ref => {'store': store, 'bin': bin, 'name': name};
}

class BinList {
  final List<BinItem> items;
  final int count, bytes, days;
  final bool sudo;
  const BinList({required this.items, this.count = 0, this.bytes = 0, this.days = 30, this.sudo = false});

  static BinList? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['items'] is! List) return null;
    return BinList(items: [
      for (final i in d['items'] as List)
        if (i is Map && _str(i['name']).isNotEmpty && _str(i['bin']).isNotEmpty)
          BinItem(store: _str(i['store']), bin: _str(i['bin']), name: _str(i['name']), path: _str(i['path']), when: _int(i['when']), size: _int(i['size']),
              days: _int(i['days']), dir: i['dir'] == true),
    ], count: _int(d['count']), bytes: _int(d['bytes']), days: _int(d['days']), sudo: d['sudo'] == true);
  }
}

/// What went into the recycle bin (to undo it), or why something did not.
class BinPut {
  final List<BinItem> moved;
  final List<String> failed;
  const BinPut(this.moved, this.failed);

  static BinPut? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['moved'] is! List) return null;
    return BinPut([
      for (final i in d['moved'] as List)
        if (i is Map && _str(i['name']).isNotEmpty) BinItem(store: _str(i['store']), bin: _str(i['bin']), name: _str(i['name']), path: _str(i['path'])),
    ], [
      if (d['failed'] is List)
        for (final f in d['failed'] as List)
          if (f is Map) '${_str(f['why'])}${f['disk'] == true ? ' Delete it for good on the web panel instead.' : ''}',
    ]);
  }
}

class BinRestored {
  final List<String> restored;
  final String why; // the first thing that was not put back, or ''
  final bool there; // because something is in its place now
  const BinRestored(this.restored, this.why, this.there);

  static BinRestored? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['restored'] is! List) return null;
    final f = d['failed'] is List && (d['failed'] as List).isNotEmpty ? (d['failed'] as List).first : null;
    return BinRestored([for (final p in d['restored'] as List) if (p is String) p], f is Map ? _str(f['why']) : '', f is Map && f['there'] == true);
  }
}
