import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:home_widget/home_widget.dart';
import 'fleet.dart';
import 'ios_group.dart';
import 'profiles.dart';
import 'widget_data.dart';

/// Pushes status to the home-screen widgets (Android widgets, and on an iPhone the WidgetKit widgets in ios/AdminPanelWidget). Off until the person switches it on (More, Home-screen widget).
/// Every call is safe: a missing plugin, a missing widget or a failed server only means the widget keeps its last numbers.
const _enabledKey = 'widget_enabled';
const _providers = ['HealthWidgetProvider', 'FleetWidgetProvider', 'ResourcesWidgetProvider'];
/// The WidgetKit "kind" of each widget on an iPhone, and the App Group the app and the widgets share (tools/ios_widget/add_widget.rb).
const _iosKinds = {'HealthWidgetProvider': 'HealthWidget', 'FleetWidgetProvider': 'FleetWidget', 'ResourcesWidgetProvider': 'ResourcesWidget'};
const iosAppGroup = 'group.gh.adminpanel.adminpanelMobile';
bool get _ios => defaultTargetPlatform == TargetPlatform.iOS;
bool _groupSet = false;
int _lastPush = 0;

/// While the app is open the widgets get fresh numbers this often (seconds). With the app closed Android decides (about every 15 minutes).
const widgetEverySeconds = 15;

/// On an iPhone the values go into the shared App Group. Without the group (a build without the widget) every call below just does nothing.
Future<void> _group() async {
  if (!_ios || _groupSet) return;
  try {
    await HomeWidget.setAppGroupId(pickGroup(await installedGroups(), iosAppGroup));
    _groupSet = true;
  } catch (_) {}
}

/// For the widget screen on an iPhone: what the signing gave this install, so "the widget shows nothing" can be explained.
Future<String?> widgetGroupNote() async {
  if (!_ios) return null;
  final g = await installedGroups();
  if (g.isEmpty) {
    return 'This install has no App Group, so the widget cannot receive numbers. A free Apple ID usually cannot give one; the app itself is not affected.';
  }
  return 'Shared storage for the widget: ${pickGroup(g, iosAppGroup)}';
}

/// iPhone only: true when this install has no App Group at all (a free Apple ID), so the widget can never get numbers.
Future<bool> widgetNoGroup() async => _ios && (await installedGroups()).isEmpty;

int _now() => DateTime.now().millisecondsSinceEpoch ~/ 1000;

bool _poked = false;

/// On or off. When it was never set, the widgets are asked to redraw once: if any is on the home screen, the native side
/// switches the feature on (putting a widget there is the person's choice), otherwise it stays off.
Future<bool> widgetEnabled() async {
  try {
    await _group();
    var v = await HomeWidget.getWidgetData<String>(_enabledKey, defaultValue: '');
    if ((v ?? '').isEmpty && !_poked && !_ios) {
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
  await _group();
  for (final e in data.entries) {
    try {
      await HomeWidget.saveWidgetData<String>(e.key, e.value);
    } catch (_) {}
  }
  for (final p in _providers) {
    try {
      await HomeWidget.updateWidget(androidName: p, iOSName: _iosKinds[p]);
    } catch (_) {}
  }
}

/// Refreshes the widgets from [servers]. Skips quietly when the widget is off, and (unless [force]) when it ran in the last minute.
Future<void> syncWidgets(List<ServerProfile> servers, {String? activeId, bool force = false}) async {
  try {
    if (!await widgetEnabled()) return;
    final t = _now();
    if (!force && t - _lastPush < widgetEverySeconds - 1) return;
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
  await _group();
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
