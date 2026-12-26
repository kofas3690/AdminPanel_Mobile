import 'models.dart';

/// Newer versions of a container's image (panel 7.9.107, contract section 57; app 0.76.23): for Docker Hub and LinuxServer.io
/// images with a version tag, the newest fix, newer minor and new major version built for this server. Change version
/// makes the container again on that tag (the Recreate job). Tolerant parsers: an odd value is left out, never invented.
final versionTagRe = RegExp(r'^[A-Za-z0-9_][A-Za-z0-9_.-]{0,127}$');
final _idRe = RegExp(r'^[0-9a-f]{64}$');

String _s(Object? v, int n) => v is String ? (v.length > n ? v.substring(0, n) : v) : '';

class NewerVersion {
  final String tag, updated, kind; // kind: fix, minor or major
  const NewerVersion(this.tag, this.updated, this.kind);

  /// In words, for the list.
  String get words => switch (kind) {
        'fix' => 'A fix of the same version',
        'minor' => 'A newer minor version',
        _ => 'A new major version: read its release notes first',
      };
}

class ContainerVersion {
  final String id, name, image, repo, tag, stack;
  final List<NewerVersion> newer; // fix, minor, major: those there are
  const ContainerVersion({required this.id, this.name = '', this.image = '', this.repo = '', this.tag = '', this.stack = '', this.newer = const []});

  static ContainerVersion? tryParse(Object? j) {
    if (j is! Map) return null;
    final id = _s(j['id'], 64), tag = _s(j['tag'], 128);
    if (!_idRe.hasMatch(id) || !versionTagRe.hasMatch(tag)) return null;
    final out = <NewerVersion>[];
    for (final k in const ['fix', 'minor', 'major']) {
      final n = j[k];
      if (n is Map && versionTagRe.hasMatch(_s(n['tag'], 128)) && _s(n['tag'], 128) != tag) out.add(NewerVersion(_s(n['tag'], 128), _s(n['updated'], 40), k));
    }
    final repo = _s(j['repo'], 200);
    return ContainerVersion(id: id, name: _s(j['name'], 100), image: _s(j['image'], 300), tag: tag, stack: _s(j['stack'], 100), newer: out,
        repo: repo.startsWith('library/') ? repo.substring(8) : repo);
  }

  bool get hasNewer => newer.isNotEmpty;

  /// The one a badge names: the fix when there is one, else the minor, else the major.
  NewerVersion? get first => newer.isEmpty ? null : newer.first;
}

class ContainerVersions {
  final List<ContainerVersion> containers;
  final String arch;
  final int failed;
  const ContainerVersions({this.containers = const [], this.arch = '', this.failed = 0});

  static ContainerVersions? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['containers'] is! List) return null;
    return ContainerVersions(arch: _s(d['arch'], 20), failed: d['failed'] is int ? d['failed'] as int : 0,
        containers: [for (final x in (d['containers'] as List).take(500)) if (ContainerVersion.tryParse(x) case final v?) v]);
  }

  ContainerVersion? of(String id) => containers.where((x) => x.id == id).firstOrNull;
}
