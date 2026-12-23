import 'health.dart';
import 'models.dart';
import 'panel_update.dart';

/// What the Android home-screen widgets may show: the server name, a score, a level, four counts and a time. Nothing else
/// ever leaves the app for the home screen (no address, token, hostname, alert text or service name).
/// Everything is a String because the widget code reads plain text preferences.
class WidgetCounts {
  final int total, healthy, warning, offline, alerts;
  const WidgetCounts(this.total, this.healthy, this.warning, this.offline, this.alerts);
}

WidgetCounts widgetCounts(List<FleetEntry> l) {
  var healthy = 0, warning = 0, offline = 0, alerts = 0;
  for (final e in l) {
    if (!e.reachable) {
      offline++;
      continue;
    }
    if (e.health!.score >= 85) { healthy++; } else { warning++; }
    alerts += e.summary!.critical + e.summary!.warning;
  }
  return WidgetCounts(l.length, healthy, warning, offline, alerts);
}

String _cpuWord(double? p) => p == null ? '-' : p < 25 ? 'Low' : p < 75 ? 'Normal' : p < 90 ? 'High' : 'Very high';

String _unitOf(String s) => s.contains(' ') ? s.substring(s.lastIndexOf(' ') + 1) : '';

/// "2.9 / 4 GB" (used / total) for the resources widget; "2.9 GB / 1 TB" when the units differ. Empty when the total is unknown.
String usageText(Usage? u) {
  if (u == null || u.total <= 0) return '';
  final used = formatBytes(u.used), total = formatBytes(u.total);
  return _unitOf(used) == _unitOf(total) ? '${used.substring(0, used.lastIndexOf(' '))} / $total' : '$used / $total';
}

/// The single-server widget shows [activeId] (the server you last opened), or the first server when that is unknown.
/// 'level' is ok | warning | critical | offline | none; 'score' is -1 when there is no score.
Map<String, String> buildWidgetData(List<FleetEntry> entries, {String? activeId, required int nowEpoch}) {
  FleetEntry? pick;
  for (final e in entries) {
    if (e.server.id == activeId) pick = e;
  }
  pick ??= entries.isEmpty ? null : entries.first;
  final c = widgetCounts(entries);
  String name = '', level = 'none';
  var score = -1;
  if (pick != null) {
    name = pick.server.name.length > 24 ? pick.server.name.substring(0, 24) : pick.server.name;
    if (pick.reachable) {
      score = pick.health!.score;
      level = pick.health!.level;
    } else {
      level = 'offline';
    }
  }
  final s = pick != null && pick.reachable ? pick.summary : null;
  return {
    'rs_cpu': s?.cpu == null ? '-1' : '${s!.cpu!.round().clamp(0, 100)}', 'rs_cpu_text': s == null ? '' : _cpuWord(s.cpu),
    'rs_mem': s?.mem == null ? '-1' : '${s!.mem!.percent.round().clamp(0, 100)}', 'rs_mem_text': usageText(s?.mem),
    'rs_disk': s?.disk == null ? '-1' : '${s!.disk!.percent.round().clamp(0, 100)}',
    // 0.76.12: within a month of full, the widget says so instead of the sizes (one short line fits under the dial)
    'rs_disk_text': s?.diskFullDays != null && s!.diskFullDays! <= diskSoonDays ? 'Full in ${fullInWords(s.diskFullDays!)}' : usageText(s?.disk),
    'hw_name': name, 'hw_score': '$score', 'hw_level': level,
    'fl_total': '${c.total}', 'fl_healthy': '${c.healthy}', 'fl_warning': '${c.warning}', 'fl_offline': '${c.offline}', 'fl_alerts': '${c.alerts}',
    'fl_time': '$nowEpoch',
    // 0.40.1: how many run an older AdminPanel than the newest any of them runs or knows is out (a count only)
    'fl_behind': '${entries.where((e) => panelBehind(e.update, newestPanel(entries.map((x) => x.update)))).length}',
  };
}

/// What is written when the widget is switched off or the last server is removed: the widgets show "Open AdminPanel".
const emptyWidgetData = <String, String>{
  'rs_cpu': '-1', 'rs_cpu_text': '', 'rs_mem': '-1', 'rs_mem_text': '', 'rs_disk': '-1', 'rs_disk_text': '',
  'hw_name': '', 'hw_score': '-1', 'hw_level': 'none',
  'fl_total': '0', 'fl_healthy': '0', 'fl_warning': '0', 'fl_offline': '0', 'fl_alerts': '0', 'fl_time': '0', 'fl_behind': '0',
};
