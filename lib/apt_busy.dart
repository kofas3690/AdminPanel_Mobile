import 'models.dart';

/// Who is holding apt (panel 6.57.0, contract section 30; app 0.43.0). Looking only: the phone can stop nothing.
/// A tolerant parser: an odd value is left out or becomes "unknown", never invented.
const aptBusyKinds = ['panel', 'automatic', 'stopped', 'installing', 'downloading', 'waiting', 'busy', 'hidden'];
const aptLockNames = ['dpkg frontend', 'dpkg', 'package lists', 'downloads', 'rpm database']; // the last on Fedora (panel 7.3.1)

/// The alerts about apt (panel 6.58.0): held for 30 minutes by a program that needs a person, and free again.
bool isAptEvent(String type) => type == 'apt_held' || type == 'apt_free';

String _cap(Object? v, int n) => v is String ? (v.length > n ? v.substring(0, n) : v) : '';

class AptHolder {
  final int pid;
  final String program, command, user, startedBy, tty, kind, hint;
  final int? seconds;
  final List<String> locks;
  final bool stopped;
  const AptHolder({required this.pid, this.program = '', this.command = '', this.user = '', this.startedBy = '', this.tty = '',
      required this.kind, this.hint = '', this.seconds, this.locks = const [], this.stopped = false});

  static AptHolder? tryParse(Object? j) {
    if (j is! Map || j['pid'] is! int || !aptBusyKinds.contains(j['kind'])) return null;
    final s = j['seconds'];
    return AptHolder(
      pid: j['pid'] as int,
      program: _cap(j['program'], 32),
      command: _cap(j['command'], 160),
      user: _cap(j['user'], 32),
      startedBy: _cap(j['started_by'], 32),
      tty: _cap(j['tty'], 16),
      kind: j['kind'] as String,
      hint: _cap(j['hint'], 300),
      seconds: s is int && s >= 0 ? s : null,
      locks: [for (final l in (j['locks'] is List ? j['locks'] as List : const [])) if (l is String && aptLockNames.contains(l)) l],
      stopped: j['stopped'] == true,
    );
  }

  /// The words on the pill.
  String get word => switch (kind) {
        'panel' => 'Panel update',
        'automatic' => 'Automatic updates',
        'stopped' => 'Paused (Ctrl+Z)',
        'installing' => 'Installing',
        'downloading' => 'Downloading',
        'waiting' => 'Waiting for an answer',
        'hidden' => 'Hidden',
        _ => 'Busy',
      };

  /// Whether it needs a person at its terminal (as opposed to only waiting).
  bool get needsYou => kind == 'stopped' || kind == 'waiting';

  /// "apt in terminal pts/2"
  String get title => '${program.isEmpty || program == '?' ? 'A program' : program}${tty.isEmpty ? '' : ' in terminal $tty'}';

  /// "process 103, as root, started by kofas, for 10 min, holds the dpkg frontend and dpkg locks"
  String get detail {
    final parts = <String>['process $pid'];
    if (user.isNotEmpty && user != '?') parts.add('as $user');
    if (startedBy.isNotEmpty && startedBy != '?' && startedBy != user) parts.add('started by $startedBy');
    final a = aptAge(seconds);
    if (a.isNotEmpty) parts.add(a);
    if (locks.length == 1) parts.add('holds the ${locks.first} lock');
    if (locks.length > 1) parts.add('holds the ${locks.sublist(0, locks.length - 1).join(', ')} and ${locks.last} locks');
    return parts.join(', ');
  }
}

String aptAge(int? s) {
  if (s == null) return '';
  if (s < 120) return 'for $s s';
  if (s < 7200) return 'for ${s ~/ 60} min';
  return 'for ${s ~/ 3600} h ${(s % 3600) ~/ 60} min';
}

class AptBusy {
  final bool free;
  final List<AptHolder> busy;
  final String tool; // 'apt', or 'dnf' on Fedora and the RHEL family (panel 7.3.1)
  const AptBusy({this.free = true, this.busy = const [], this.tool = 'apt'});

  static AptBusy? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['busy'] is! List) return null;
    final rows = [for (final x in d['busy'] as List) AptHolder.tryParse(x)].whereType<AptHolder>().take(16).toList();
    final others = rows.where((x) => x.kind != 'panel').toList();
    // trust the rows over the flag: if anything but the panel's job is listed, apt is not free
    return AptBusy(free: others.isEmpty, busy: rows, tool: d['tool'] == 'dnf' ? 'dnf' : 'apt');
  }

  /// The programs to show: the panel's own job is already followed on the Updates screen.
  List<AptHolder> get others => [for (final x in busy) if (x.kind != 'panel') x];

  String get headline => others.isEmpty
      ? '$tool is free'
      : others.length == 1
          ? 'Another program is using $tool'
          : '${others.length} other programs are using $tool';
}
