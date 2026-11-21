import 'health.dart';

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
  return {
    'hw_name': name, 'hw_score': '$score', 'hw_level': level,
    'fl_total': '${c.total}', 'fl_healthy': '${c.healthy}', 'fl_warning': '${c.warning}', 'fl_offline': '${c.offline}', 'fl_alerts': '${c.alerts}',
    'fl_time': '$nowEpoch',
  };
}

/// What is written when the widget is switched off or the last server is removed: the widgets show "Open AdminPanel".
const emptyWidgetData = <String, String>{
  'hw_name': '', 'hw_score': '-1', 'hw_level': 'none',
  'fl_total': '0', 'fl_healthy': '0', 'fl_warning': '0', 'fl_offline': '0', 'fl_alerts': '0', 'fl_time': '0',
};
