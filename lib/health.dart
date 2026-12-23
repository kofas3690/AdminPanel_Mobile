import 'clock.dart';
import 'fleet_schedule.dart';
import 'models.dart';
import 'panel_update.dart';
import 'profiles.dart';

/// One number (0 to 100) that says how a server is doing, worked out on the phone from the summary the panel already sends.
/// It is only a summary: [reasons] always lists what lowered it, so the number can be checked against the real alerts.
class Health {
  final int score;
  final List<String> reasons; // biggest first; empty when nothing lowered the score
  final List<int> points; // points taken off for each reason, same order
  final List<String> good; // things that are fine, for "what keeps it high"
  const Health(this.score, this.reasons, {this.points = const [], this.good = const []});

  String get word => score >= 85 ? 'Good' : score >= 60 ? 'Fair' : 'Poor';

  /// 'ok' | 'warning' | 'critical', the same words the server status uses.
  String get level => score >= 85 ? 'ok' : score >= 60 ? 'warning' : 'critical';
}

Health healthScore(Summary s) {
  final parts = <(int, String)>[]; // points taken off, why
  void take(int pts, String why) { if (pts > 0) parts.add((pts, why)); }

  take((s.critical * 25).clamp(0, 60), s.critical == 1 ? '1 critical alert' : '${s.critical} critical alerts');
  take((s.warning * 8).clamp(0, 24), s.warning == 1 ? '1 warning' : '${s.warning} warnings');
  final disk = s.disk?.percent;
  if (disk != null) take(disk >= 95 ? 20 : disk >= 85 ? 10 : 0, 'Disk ${disk.round()}% full');
  final mem = s.mem?.percent;
  if (mem != null) take(mem >= 95 ? 10 : mem >= 90 ? 5 : 0, 'Memory ${mem.round()}% used');
  final cpu = s.cpu;
  if (cpu != null) take(cpu >= 95 ? 5 : 0, 'CPU ${cpu.round()}% busy');
  if (s.rebootRequired) take(3, 'A restart is needed');
  final b = s.backupLine;
  if (b != null && b.contains('FAILED')) take(15, 'Last backup failed');
  if (b == 'No backup yet') take(5, 'No backup yet');
  if (!s.alertsKnown) take(5, 'Alerts could not be read');

  parts.sort((a, b) => b.$1.compareTo(a.$1));
  final total = parts.fold<int>(0, (a, p) => a + p.$1);
  final good = <String>[
    if (s.alertsKnown && s.critical == 0 && s.warning == 0) 'No active alerts',
    if ((mem == null || mem < 90) && (cpu == null || cpu < 95)) 'CPU and memory normal',
    if (disk != null && disk < 85) 'Disk has room',
    if (b != null && b.contains('succeeded')) 'Last backup succeeded',
    if (!s.rebootRequired) 'No restart needed',
  ];
  return Health((100 - total).clamp(0, 100), [for (final p in parts) p.$2], points: [for (final p in parts) p.$1], good: good);
}

/// How one server looks in the fleet overview: its summary and health, or why there is none.
class FleetEntry {
  final ServerProfile server;
  final Summary? summary;
  final Health? health;
  final String? problem; // 'offline' | 'revoked' | a short reason; null when the summary is there
  final PanelUpdate? update; // the panel's version and the newest it knows (panel 6.51.0); null on older panels (app 0.40.0)
  final FleetSchedule? schedule; // its scheduled updates of other servers (panel 6.64.0); null on older panels (app 0.46.0)
  final ClockHealth? clock; // its clock (panel 6.66.0); null on older panels (app 0.48.0)
  final int? clockSkew; // seconds its clock is ahead of this phone's (negative: behind); null when unknown
  const FleetEntry(this.server, {this.summary, this.health, this.problem, this.update, this.schedule, this.clock, this.clockSkew});

  /// What is wrong with its clock, in one line, or null: the server's own verdict first; otherwise more than 2 minutes from
  /// this phone's clock (phones keep the network's time, so the server is the likely one to be wrong).
  String? get clockLine {
    final k = clock;
    if (k == null || !reachable) return null;
    if (k.hasProblem) return k.title.isNotEmpty ? k.title : k.word;
    final s = clockSkew;
    if (s != null && s.abs() > clockFar) return 'Its clock is ${skewWords(s)} this phone\'s';
    return null;
  }

  bool get reachable => summary != null;

  /// Lower sorts first: unreachable servers, then the lowest score.
  int get order => !reachable ? -1 : health!.score;
}

/// Worst first, so the servers that need attention are at the top; ties keep the order the person arranged.
List<FleetEntry> sortFleet(List<FleetEntry> l) {
  final idx = {for (var i = 0; i < l.length; i++) l[i]: i};
  return [...l]..sort((a, b) => a.order != b.order ? a.order.compareTo(b.order) : idx[a]!.compareTo(idx[b]!));
}

/// "3 of 4 servers are healthy" and so on.
String fleetHeadline(List<FleetEntry> l) {
  if (l.isEmpty) return 'No servers paired';
  final good = l.where((e) => e.reachable && e.health!.score >= 85).length;
  final down = l.where((e) => !e.reachable).length;
  final base = '$good of ${l.length} ${l.length == 1 ? 'server is' : 'servers are'} healthy';
  return down == 0 ? base : '$base, $down unreachable';
}

/// 0.76.13: the reachable servers whose main disk would be full within a month (panel 7.9.91), soonest first.
List<FleetEntry> diskSoon(List<FleetEntry> l) =>
    [...l.where((e) => e.reachable && e.summary!.diskFullWords != null)]..sort((a, b) => a.summary!.diskFullDays!.compareTo(b.summary!.diskFullDays!));

/// "2 servers' disks would be full within a month. Web first, in ~12 days." or null when none.
String? diskSoonLine(List<FleetEntry> l) {
  final s = diskSoon(l);
  if (s.isEmpty) return null;
  final first = s.first;
  final when = 'in ~${fullInWords(first.summary!.diskFullDays!)}';
  return s.length == 1
      ? '${first.server.name}\'s disk would be full $when at last week\'s rate.'
      : '${s.length} servers\' disks would be full within a month. ${first.server.name} first, $when.';
}
