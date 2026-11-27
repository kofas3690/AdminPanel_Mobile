import 'models.dart';

/// Disk health on the phone (panel 6.55.0, contract section 29; app 0.42.0). Looking only.
/// A tolerant parser: an odd value becomes "unknown" (null), never an invented number.
const diskStatuses = ['ok', 'warning', 'failing', 'asleep', 'unavailable'];

int? _int(Object? v, int lo, int hi) => v is int && v >= lo && v <= hi ? v : null;

class DiskHealth {
  final String device, model, kind, status;
  final int size;
  final List<String> reasons;
  final int? temp, hours, cycles, wear;
  const DiskHealth({required this.device, this.model = '', this.kind = 'disk', this.status = 'unavailable', this.size = 0,
      this.reasons = const [], this.temp, this.hours, this.cycles, this.wear});

  static DiskHealth? tryParse(Object? j) {
    if (j is! Map || j['device'] is! String || (j['device'] as String).isEmpty) return null;
    String s(String k) => j[k] is String ? j[k] as String : '';
    return DiskHealth(
      device: (j['device'] as String).length > 32 ? (j['device'] as String).substring(0, 32) : j['device'] as String,
      model: s('model').length > 80 ? s('model').substring(0, 80) : s('model'),
      kind: const ['nvme', 'ssd', 'hdd', 'disk'].contains(s('kind')) ? s('kind') : 'disk',
      status: diskStatuses.contains(s('status')) ? s('status') : 'unavailable',
      size: _int(j['size'], 0, 1 << 53) ?? 0,
      reasons: [for (final r in (j['reasons'] is List ? j['reasons'] as List : const [])) if (r is String) r].take(6).toList(),
      temp: _int(j['temp'], -40, 150),
      hours: _int(j['hours'], 0, 10000000),
      cycles: _int(j['cycles'], 0, 100000000),
      wear: _int(j['wear'], 0, 255),
    );
  }

  /// The word on the pill.
  String get word => switch (status) {
        'ok' => 'Healthy',
        'warning' => 'Warning signs',
        'failing' => 'Failing',
        'asleep' => 'Asleep',
        _ => 'No SMART',
      };

  String get kindWord => switch (kind) { 'nvme' => 'NVMe SSD', 'ssd' => 'SSD', 'hdd' => 'Hard disk', _ => 'Disk' };

  /// "5,321 h (about 7 months)" style: how long the disk has been powered on.
  String? get age {
    final h = hours;
    if (h == null) return null;
    final days = h ~/ 24;
    final rough = days >= 730 ? 'about ${(days / 365).round()} years' : days >= 60 ? 'about ${(days / 30).round()} months' : '$days days';
    return '$h h ($rough)';
  }
}

class DiskReport {
  final int? checked;
  final bool? installed;
  final List<DiskHealth> disks;
  const DiskReport({this.checked, this.installed, this.disks = const []});

  static DiskReport? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['disks'] is! List) return null;
    final out = <DiskHealth>[];
    for (final e in d['disks'] as List) {
      final x = DiskHealth.tryParse(e);
      if (x != null) out.add(x);
      if (out.length >= 32) break;
    }
    // worst first, so a failing disk is at the top
    const rank = {'failing': 0, 'warning': 1, 'ok': 2, 'asleep': 3, 'unavailable': 4};
    final pos = {for (var i = 0; i < out.length; i++) out[i]: i};       // List.sort is not stable: keep the panel's order within a status
    out.sort((a, b) { final c = rank[a.status]!.compareTo(rank[b.status]!); return c != 0 ? c : pos[a]!.compareTo(pos[b]!); });
    return DiskReport(checked: d['checked'] is int ? d['checked'] as int : null, installed: d['installed'] is bool ? d['installed'] as bool : null, disks: out);
  }

  int count(String status) => disks.where((x) => x.status == status).length;

  /// One line for the top of the screen.
  String get headline {
    if (checked == null) return 'No reading yet';
    if (installed == false) return 'smartmontools is not installed';
    final f = count('failing'), w = count('warning');
    if (f > 0) return '$f disk${f == 1 ? ' is' : 's are'} failing';
    if (w > 0) return '$w disk${w == 1 ? ' shows' : 's show'} warning signs';
    if (count('ok') > 0) return 'All disks with SMART are healthy';
    return 'No disk here reports SMART';
  }
}
