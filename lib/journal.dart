import 'models.dart';

/// The system journal on the phone (panel 7.9.46, the web's Logs explorer of 7.9.44; app 0.67.0). Read only.
/// Contract section 44: entries are the newest that match, oldest first; the chart's buckets are [t, errors,
/// warnings, other]; an entry's fields are a chosen few, never the command line.

const journalRanges = ['1h', '6h', '24h', '7d', 'boot'];
const journalRangeLabels = {'1h': '1 h', '6h': '6 h', '24h': '24 h', '7d': '7 d', 'boot': 'Boot'};
const journalRangeSeconds = {'1h': 3600, '6h': 21600, '24h': 86400, '7d': 604800};
const prioNames = ['Emergency', 'Alert', 'Critical', 'Error', 'Warning', 'Notice', 'Info', 'Debug'];
/// The priority filter: a level and everything worse; -1 is everything.
const prioChoices = [(3, 'Errors'), (4, 'Warnings and worse'), (6, 'Info and worse'), (-1, 'Everything')];
const journalMinWindow = 60;
const maxJournalEntries = 500;

int _int(Object? v) => v is num ? v.toInt() : 0;
String _str(Object? v, [int max = 2000]) {
  final s = v is String ? v : '';
  return s.length > max ? s.substring(0, max) : s;
}

/// 'err' (priority 0 to 3), 'warn' (4) or 'other' (5 to 7).
String prioLevel(int p) => p <= 3 ? 'err' : p == 4 ? 'warn' : 'other';
String prioName(int p) => p >= 0 && p < prioNames.length ? prioNames[p] : 'Info';

class JournalEntry {
  final int t; // milliseconds
  final int p;
  final String u, m, c;
  const JournalEntry(this.t, this.p, this.u, this.m, this.c);
  DateTime get time => DateTime.fromMillisecondsSinceEpoch(t);
}

class JournalList {
  final List<JournalEntry> entries; // oldest first
  final String cursor;
  final int lines;
  final bool more;
  const JournalList(this.entries, this.cursor, this.lines, this.more);

  static JournalList? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['entries'] is! List) return null;
    final out = <JournalEntry>[];
    for (final e in d['entries'] as List) {
      if (e is! Map || e['t'] is! num) continue;
      if (out.length >= maxJournalEntries) break;
      final p = _int(e['p']);
      out.add(JournalEntry(_int(e['t']), p >= 0 && p <= 7 ? p : 6, _str(e['u'], 80), _str(e['m']), _str(e['c'], 400)));
    }
    return JournalList(out, _str(d['cursor'], 400), _int(d['lines']), d['more'] == true);
  }
}

class JournalBucket {
  final int t, err, warn, other;
  const JournalBucket(this.t, this.err, this.warn, this.other);
  int get total => err + warn + other;
}

class JournalVolume {
  final int from, to, step, total;
  final bool partial;
  final List<JournalBucket> buckets;
  const JournalVolume(this.from, this.to, this.step, this.total, this.partial, this.buckets);

  int get errors => buckets.fold(0, (a, b) => a + b.err);
  int get warnings => buckets.fold(0, (a, b) => a + b.warn);
  int get peak => buckets.fold(0, (a, b) => b.total > a ? b.total : a);

  static JournalVolume? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['buckets'] is! List) return null;
    final out = <JournalBucket>[];
    for (final b in d['buckets'] as List) {
      if (b is! List || b.length < 4 || b[0] is! num) continue;
      if (out.length >= 1000) break;
      out.add(JournalBucket(_int(b[0]), _int(b[1]), _int(b[2]), _int(b[3])));
    }
    final step = _int(d['step_seconds']);
    return JournalVolume(_int(d['from']), _int(d['to']), step > 0 ? step : 60, _int(d['total']), d['partial'] == true, out);
  }
}

class JournalDetail {
  final int t, p;
  final String m;
  final Map<String, String> fields;
  const JournalDetail(this.t, this.p, this.m, this.fields);

  static JournalDetail? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['t'] is! num) return null;
    final f = <String, String>{};
    if (d['fields'] is Map) {
      for (final e in (d['fields'] as Map).entries) {
        if (e.key is String && e.value is String && f.length < 40) f[e.key as String] = _str(e.value, 300);
      }
    }
    return JournalDetail(_int(d['t']), _int(d['p']), _str(d['m'], 4000), f);
  }
}

List<String>? parseSources(Object? json) {
  final d = envelopeData(json);
  if (d == null || d['sources'] is! List) return null;
  return [for (final s in d['sources'] as List) if (s is String && s.isNotEmpty) s].take(500).toList();
}

/// Plain words for a journal field's name.
const fieldWords = {
  '_SYSTEMD_UNIT': 'Unit', '_SYSTEMD_USER_UNIT': 'User unit', 'SYSLOG_IDENTIFIER': 'Source', '_COMM': 'Program', '_EXE': 'Executable',
  '_PID': 'Process', '_UID': 'User id', '_GID': 'Group id', '_HOSTNAME': 'Host', '_TRANSPORT': 'Came by', 'SYSLOG_FACILITY': 'Facility',
  'CONTAINER_NAME': 'Container', 'CONTAINER_ID': 'Container id', 'IMAGE_NAME': 'Image', 'UNIT': 'About unit', 'MESSAGE_ID': 'Message id',
  'ERRNO': 'Error number', 'CODE_FILE': 'Code file', 'CODE_LINE': 'Code line', 'CODE_FUNC': 'Code function', '_BOOT_ID': 'Boot',
};
