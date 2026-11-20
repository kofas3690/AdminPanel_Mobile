import 'models.dart';
import 'version.dart';

/// Records (panel 6.9.0, contract section 14): audit log, incident timeline, incidents, and the exports built from them.
/// The panel redacts first; this file only parses what it sends and never adds detail of its own.
int? _i(Object? v) => v is num && v.isFinite ? v.toInt() : null;
String? _s(Object? v) => v is String && v.isNotEmpty ? v : null;

const maxAuditRows = 200; // per loaded list: the panel pages by 100
const maxTimelineRows = 600; // the panel caps at 500
const maxIncidents = 40;
const exportRowCap = 2000; // an export asks the person to narrow the range beyond this (it goes through the clipboard)

class AuditRow {
  final String id, actor, action, label, result; // result: ok | failed | denied | info (anything else shows as info)
  final int t;
  final String? target, via, phone, requestId, ip, ipMasked;
  final Map<String, String> detail;
  const AuditRow({
    required this.id, required this.t, required this.actor, required this.action, required this.label, this.result = 'info',
    this.target, this.via, this.phone, this.requestId, this.ip, this.ipMasked, this.detail = const {},
  });

  bool get failed => result == 'failed' || result == 'denied';

  static AuditRow? tryParse(Object? j) {
    if (j is! Map || j['id'] is! String) return null;
    final t = _i(j['t']);
    if (t == null) return null;
    final d = <String, String>{};
    if (j['detail'] is Map) {
      for (final e in (j['detail'] as Map).entries) {
        if (e.key is String && (e.value is String || e.value is num || e.value is bool)) d[e.key as String] = '${e.value}';
      }
    }
    final action = '${j['action'] ?? ''}';
    final r = '${j['result'] ?? 'info'}';
    return AuditRow(
      id: j['id'] as String, t: t, actor: '${j['actor'] ?? ''}', action: action, label: _s(j['label']) ?? action,
      result: const {'ok', 'failed', 'denied', 'info'}.contains(r) ? r : 'info',
      target: _s(j['target']), via: _s(j['via']), phone: _s(j['phone']), requestId: _s(j['request_id']),
      ip: _s(j['ip']), ipMasked: _s(j['ip_masked']), detail: d,
    );
  }
}

class NamedChoice {
  final String name, label;
  const NamedChoice(this.name, this.label);
}

class AuditPage {
  final List<AuditRow> items;
  final String? nextCursor;
  final int matching;
  final bool capped;
  final List<String>? actors; // only on the first page
  final List<NamedChoice>? actions;
  const AuditPage(this.items, this.nextCursor, this.matching, this.capped, this.actors, this.actions);

  static AuditPage? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['items'] is! List) return null;
    final rows = <AuditRow>[];
    for (final e in d['items'] as List) {
      final r = AuditRow.tryParse(e);
      if (r != null) rows.add(r);
    }
    final acts = d['actions'];
    return AuditPage(
      rows, _s(d['next_cursor']), _i(d['matching']) ?? rows.length, d['capped'] == true,
      d['actors'] is List ? [for (final a in d['actors'] as List) if (a is String) a] : null,
      acts is List ? [for (final a in acts) if (a is Map && a['name'] is String) NamedChoice(a['name'] as String, _s(a['label']) ?? a['name'] as String)] : null,
    );
  }
}

class TimelineItem {
  final String id, source, type, severity, title, detail; // source: alert | action
  final int t;
  final String? actor, via, result;
  final bool muted;
  const TimelineItem({
    required this.id, required this.t, required this.source, required this.type, required this.severity, required this.title,
    this.detail = '', this.actor, this.via, this.result, this.muted = false,
  });
  bool get isAction => source == 'action';

  static TimelineItem? tryParse(Object? j) {
    if (j is! Map || j['id'] is! String || j['title'] is! String) return null;
    final t = _i(j['t']);
    if (t == null) return null;
    return TimelineItem(
      id: j['id'] as String, t: t, source: '${j['source'] ?? 'alert'}', type: '${j['type'] ?? ''}', severity: '${j['severity'] ?? 'info'}',
      title: j['title'] as String, detail: '${j['detail'] ?? ''}', actor: _s(j['actor']), via: _s(j['via']), result: _s(j['result']), muted: j['muted'] == true,
    );
  }
}

class SourceState {
  final bool ok;
  final String? note;
  const SourceState(this.ok, this.note);
}

class Timeline {
  final List<TimelineItem> items;
  final bool truncated;
  final int from, to;
  final Map<String, SourceState> sources;
  const Timeline(this.items, this.truncated, this.from, this.to, this.sources);

  /// Notes about sources that could not be read ("backup events unavailable" style), shown above the list.
  List<String> get gaps => [for (final e in sources.entries) if (!e.value.ok) e.value.note ?? 'The ${e.key} source could not be read.'];

  static Timeline? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['items'] is! List) return null;
    final out = <TimelineItem>[];
    for (final e in d['items'] as List) {
      final x = TimelineItem.tryParse(e);
      if (x != null) out.add(x);
      if (out.length >= maxTimelineRows) break;
    }
    final w = d['window'] is Map ? d['window'] as Map : const {};
    final src = <String, SourceState>{};
    if (d['sources'] is Map) {
      for (final e in (d['sources'] as Map).entries) {
        if (e.key is String && e.value is Map) src[e.key as String] = SourceState((e.value as Map)['ok'] != false, _s((e.value as Map)['note']));
      }
    }
    return Timeline(out, d['truncated'] == true, _i(w['from']) ?? 0, _i(w['to']) ?? 0, src);
  }
}

class Incident {
  final String id, title;
  final int start, end, count, critical, held;
  final List<String> targets;
  final bool ongoing;
  const Incident({required this.id, required this.title, required this.start, required this.end, this.count = 0, this.critical = 0, this.held = 0, this.targets = const [], this.ongoing = false});

  static List<Incident>? parseList(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['items'] is! List) return null;
    final out = <Incident>[];
    for (final e in d['items'] as List) {
      if (e is! Map || e['id'] is! String) continue;
      final s = _i(e['start']), en = _i(e['end']);
      if (s == null || en == null) continue;
      out.add(Incident(
        id: e['id'] as String, title: _s(e['title']) ?? 'Incident', start: s, end: en, count: _i(e['count']) ?? 0, critical: _i(e['critical']) ?? 0,
        held: _i(e['held']) ?? 0, targets: [for (final t in (e['targets'] is List ? e['targets'] as List : const []) ) if (t is String) t], ongoing: e['ongoing'] == true,
      ));
      if (out.length >= maxIncidents) break;
    }
    return out;
  }
}

// ---- exports (built here from what the panel already redacted; they carry no more than the screen) ----

/// "2026-11-20 14:25:23Z"
String isoUtc(int t) {
  final d = DateTime.fromMillisecondsSinceEpoch(t * 1000, isUtc: true);
  String p(int n, [int w = 2]) => n.toString().padLeft(w, '0');
  return '${p(d.year, 4)}-${p(d.month)}-${p(d.day)} ${p(d.hour)}:${p(d.minute)}:${p(d.second)}Z';
}

/// One CSV cell: a value that a spreadsheet would run as a formula gets a leading quote, and anything with a comma,
/// quote or line break is quoted.
String csvCell(String v) {
  var s = v.replaceAll('\r', ' ').replaceAll('\n', ' ');
  if (s.isNotEmpty && '=+-@\t'.contains(s[0])) s = "'$s";
  return s.contains(',') || s.contains('"') ? '"${s.replaceAll('"', '""')}"' : s;
}

String _addr(AuditRow r, bool mask) => mask ? (r.ipMasked ?? '') : (r.ip ?? '');

String auditCsv(List<AuditRow> rows, {required bool maskAddresses}) {
  final b = StringBuffer('time (UTC),person,address,action,what happened,target,result,via,phone,request id\r\n');
  for (final r in rows) {
    b.write([isoUtc(r.t), r.actor, _addr(r, maskAddresses), r.action, r.label, r.target ?? '', r.result, r.via ?? '', r.phone ?? '', r.requestId ?? ''].map(csvCell).join(','));
    b.write('\r\n');
  }
  return b.toString();
}

String auditText(List<AuditRow> rows, {required bool maskAddresses, required String serverName, required String filters}) {
  final b = StringBuffer('Audit log - $serverName\n$filters\n${rows.length} entries${maskAddresses ? ', addresses shortened' : ''}\n\n');
  for (final r in rows) {
    final bits = [r.label, if (r.target != null) r.target!, 'by ${r.actor.isEmpty ? 'unknown' : r.actor}', if (r.via != null) 'via ${r.via}', if (_addr(r, maskAddresses).isNotEmpty) 'from ${_addr(r, maskAddresses)}'];
    b.write('${isoUtc(r.t)}  [${r.result}]  ${bits.join(', ')}\n');
  }
  return b.toString();
}

String timelineText(Timeline tl, {required String serverName, required String heading}) {
  final b = StringBuffer('$heading - $serverName\n${isoUtc(tl.from)} to ${isoUtc(tl.to)}\n${tl.items.length} entries${tl.truncated ? ' (the list was cut at the panel limit)' : ''}\n');
  for (final g in tl.gaps) {
    b.write('NOTE: $g\n');
  }
  b.write('\n');
  for (final i in tl.items) {
    final who = i.actor == null ? '' : ' (by ${i.actor}${i.via == null ? '' : ', via ${i.via}'})';
    b.write('${isoUtc(i.t)}  [${i.severity.toUpperCase()}]${i.muted ? ' [held]' : ''}  ${i.title}$who${i.detail.isEmpty ? '' : ' - ${i.detail}'}\n');
  }
  b.write('\nGenerated by AdminPanel Mobile $appVersion. Secrets, paths and commands are never included.\n');
  return b.toString();
}

String timelineCsv(Timeline tl) {
  final b = StringBuffer('time (UTC),source,severity,held,title,detail,person,via,result\r\n');
  for (final i in tl.items) {
    b.write([isoUtc(i.t), i.source, i.severity, i.muted ? 'yes' : '', i.title, i.detail, i.actor ?? '', i.via ?? '', i.result ?? ''].map(csvCell).join(','));
    b.write('\r\n');
  }
  return b.toString();
}
