import 'package:home_widget/home_widget.dart';
import 'fleet.dart';
import 'profiles.dart';
import 'widget_data.dart';

/// Pushes status to the Android home-screen widgets. Off until the person switches it on (More, Home-screen widget).
/// Every call is safe: a missing plugin, a missing widget or a failed server only means the widget keeps its last numbers.
const _enabledKey = 'widget_enabled';
const _providers = ['HealthWidgetProvider', 'FleetWidgetProvider', 'ResourcesWidgetProvider'];
int _lastPush = 0;

int _now() => DateTime.now().millisecondsSinceEpoch ~/ 1000;

bool _poked = false;

/// On or off. When it was never set, the widgets are asked to redraw once: if any is on the home screen, the native side
/// switches the feature on (putting a widget there is the person's choice), otherwise it stays off.
Future<bool> widgetEnabled() async {
  try {
    var v = await HomeWidget.getWidgetData<String>(_enabledKey, defaultValue: '');
    if ((v ?? '').isEmpty && !_poked) {
      _poked = true;
      for (final p in _providers) {
        await HomeWidget.updateWidget(androidName: p);
      }
      await Future<void>.delayed(const Duration(milliseconds: 400));
      v = await HomeWidget.getWidgetData<String>(_enabledKey, defaultValue: '');
    }
    return v == 'true';
  } catch (_) {
    return false;
  }
}

Future<void> _write(Map<String, String> data) async {
  // One value that cannot be saved must not stop the others (a half-written widget shows zeros), and one widget that cannot
  // be redrawn must not stop the rest.
  for (final e in data.entries) {
    try {
      await HomeWidget.saveWidgetData<String>(e.key, e.value);
    } catch (_) {}
  }
  for (final p in _providers) {
    try {
      await HomeWidget.updateWidget(androidName: p);
    } catch (_) {}
  }
}

/// Refreshes the widgets from [servers]. Skips quietly when the widget is off, and (unless [force]) when it ran in the last minute.
Future<void> syncWidgets(List<ServerProfile> servers, {String? activeId, bool force = false}) async {
  try {
    if (!await widgetEnabled()) return;
    final t = _now();
    if (!force && t - _lastPush < 60) return;
    _lastPush = t;
    if (servers.isEmpty) {
      await _write(emptyWidgetData);
      return;
    }
    final entries = await loadFleet(servers);
    await _write(buildWidgetData(entries, activeId: activeId, nowEpoch: _now()));
  } catch (_) {}
}

/// Switches the widgets on or off. Off wipes what was saved for them.
Future<void> setWidgetEnabled(bool on, List<ServerProfile> servers, {String? activeId}) async {
  try {
    await HomeWidget.saveWidgetData<String>(_enabledKey, on ? 'true' : 'false');
  } catch (_) {}
  if (on) {
    await syncWidgets(servers, activeId: activeId, force: true);
  } else {
    await _write(emptyWidgetData);
  }
}

/// When this phone last pushed numbers (seconds since 1970), or null.
Future<int?> widgetLastPush() async {
  try {
    final v = int.tryParse(await HomeWidget.getWidgetData<String>('fl_time', defaultValue: '0') ?? '0');
    return v == null || v <= 0 ? null : v;
  } catch (_) {
    return null;
  }
}
