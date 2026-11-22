import 'models.dart';

/// Browsing and restoring backups from the phone (panel 6.31.0, contract section 22). Tolerant parsers: an odd field is "unknown",
/// never invented. A restore only copies into a protected folder on the server; nothing here touches live files.
int _i(Object? v) => v is num && v.isFinite ? v.toInt() : 0;
String _s(Object? v) => v is String ? v : '';

/// A copy's file name is `adminpanel-backup-YYYYMMDD-HHMMSS.tar.gz`; the folder a restore makes has the same name without `.tar.gz`.
final _copyRe = RegExp(r'^adminpanel-backup-(\d{4})(\d{2})(\d{2})-(\d{2})(\d{2})(\d{2})(\.tar\.gz)?$');

/// "20 Nov 2026, 02:00" for a copy or restored-folder name, or the name itself when it is not in that shape.
String copyLabel(String name) {
  final m = _copyRe.firstMatch(name);
  if (m == null) return name;
  final t = DateTime(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!), int.parse(m[4]!), int.parse(m[5]!));
  return formatWhen(t);
}

class RestoreFile {
  final String name;
  final int size;
  final String kind; // f file, d folder, l link, o other
  const RestoreFile(this.name, this.size, this.kind);
  bool get isDir => kind == 'd';

  static RestoreFile? tryParse(Object? j) {
    if (j is! Map || j['name'] is! String || (j['name'] as String).isEmpty) return null;
    final k = _s(j['kind']);
    return RestoreFile(j['name'] as String, _i(j['size']), const {'f', 'd', 'l', 'o'}.contains(k) ? k : 'o');
  }
}

class RestoreFiles {
  final String name;
  final int total, matched;
  final bool truncated; // more matched than the panel sent
  final List<RestoreFile> files;
  const RestoreFiles({required this.name, this.total = 0, this.matched = 0, this.truncated = false, this.files = const []});

  static RestoreFiles? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['files'] is! List) return null;
    final out = <RestoreFile>[];
    for (final e in d['files'] as List) {
      final f = RestoreFile.tryParse(e);
      if (f != null) out.add(f);
      if (out.length >= 1000) break; // the panel sends at most this many; this only bounds a misbehaving server
    }
    return RestoreFiles(name: _s(d['name']), total: _i(d['total']), matched: _i(d['matched']), truncated: d['truncated'] == true, files: out);
  }
}

class RestoreDone {
  final String folder;
  final int restored, skipped;
  const RestoreDone({required this.folder, this.restored = 0, this.skipped = 0});

  static RestoreDone? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['folder'] is! String) return null;
    return RestoreDone(folder: d['folder'] as String, restored: _i(d['restored']), skipped: _i(d['skipped']));
  }
}

class RestoredFolder {
  final String name;
  final int files, size, t;
  const RestoredFolder({required this.name, this.files = 0, this.size = 0, this.t = 0});
}

class RestoredFolders {
  final List<RestoredFolder> items;
  const RestoredFolders(this.items);

  static RestoredFolders? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['restores'] is! List) return null;
    final out = <RestoredFolder>[];
    for (final e in d['restores'] as List) {
      if (e is! Map || e['name'] is! String || (e['name'] as String).isEmpty) continue;
      out.add(RestoredFolder(name: e['name'] as String, files: _i(e['files']), size: _i(e['size']), t: _i(e['t'])));
      if (out.length >= 10) break;
    }
    return RestoredFolders(out);
  }
}
