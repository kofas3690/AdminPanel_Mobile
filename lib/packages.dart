import 'models.dart';

/// Software on the server (panel 6.47.0, contract section 26): search, the plan apt makes for a change, and starting it.
/// Tolerant parsers: an odd field is left out, never invented.
const packageMaxResults = 60;
final packageNameRe = RegExp(r'^[a-z0-9][a-z0-9+.-]{1,99}$');
final packageTermRe = RegExp(r'^[A-Za-z0-9 .+_-]{2,40}$');

String _s(Object? v) => v is String ? v : '';

class PackageHit {
  final String name, summary, version;
  final bool installed;
  const PackageHit({required this.name, this.summary = '', this.installed = false, this.version = ''});

  static PackageHit? tryParse(Object? j) {
    if (j is! Map) return null;
    final n = _s(j['name']);
    if (!packageNameRe.hasMatch(n)) return null;
    return PackageHit(name: n, summary: _s(j['summary']), installed: j['installed'] == true, version: _s(j['version']));
  }
}

class PackageSearch {
  final List<PackageHit> results;
  final bool capped;
  const PackageSearch(this.results, this.capped);

  static PackageSearch? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['results'] is! List) return null;
    final out = <PackageHit>[];
    for (final e in d['results'] as List) {
      final h = PackageHit.tryParse(e);
      if (h != null) out.add(h);
      if (out.length >= packageMaxResults) break;
    }
    return PackageSearch(out, d['capped'] == true);
  }
}

/// What apt's own dry run says a change would do.
class PackagePlan {
  final String action, name, size;
  final List<String> add, remove;
  const PackagePlan({required this.action, required this.name, this.add = const [], this.remove = const [], this.size = ''});

  static PackagePlan? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null) return null;
    final a = _s(d['action']), n = _s(d['name']);
    if ((a != 'install' && a != 'remove') || !packageNameRe.hasMatch(n)) return null;
    List<String> names(Object? v) => v is List ? <String>[for (final x in v) if (x is String && packageNameRe.hasMatch(x)) x].take(100).toList() : const <String>[];
    return PackagePlan(action: a, name: n, add: names(d['add']), remove: names(d['remove']), size: _s(d['size']));
  }

  bool get install => action == 'install';

  /// Plain sentences for the confirmation: what happens, in the order a person needs to read it.
  List<String> get impacts {
    final out = <String>[];
    if (install) {
      final extra = add.where((x) => x != name).toList();
      out.add(extra.isEmpty ? 'Installs $name.' : 'Installs $name and ${extra.length} package${extra.length == 1 ? '' : 's'} it needs: ${extra.take(8).join(', ')}${extra.length > 8 ? ', ...' : ''}.');
    } else {
      final extra = remove.where((x) => x != name).toList();
      out.add(extra.isEmpty ? 'Removes $name.' : 'Removes $name and ${extra.length} package${extra.length == 1 ? '' : 's'} that depend on it: ${extra.take(8).join(', ')}${extra.length > 8 ? ', ...' : ''}.');
    }
    if (size.isNotEmpty) out.add(size);
    out.add('It runs on the server as the system administrator (root). Only one software job runs at a time.');
    out.add('The panel records who did this.');
    return out;
  }
}
