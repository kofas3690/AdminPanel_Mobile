import 'dart:ui' show DartPluginRegistrant;
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:workmanager/workmanager.dart';
import 'api.dart';
import 'home_widget_sync.dart';
import 'models.dart';
import 'profiles.dart';
import 'store.dart';

/// Alerts while the app is closed: Android runs this check about every 15 minutes (the system picks the exact time to
/// save battery), asks the panel what is new since the last alert this phone saw, and shows a notification.
/// The panel decides what this phone should hear about (its registered preferences); the app only shows titles.
const _task = 'adminpanel-alerts';
final _plugin = FlutterLocalNotificationsPlugin();
const _details = NotificationDetails(
  android: AndroidNotificationDetails('alerts', 'Server alerts',
      channelDescription: 'Problems found on your server', importance: Importance.high, priority: Priority.high),
  iOS: DarwinNotificationDetails(presentAlert: true, presentBadge: true, presentSound: true),
);

/// Background checks every 15 minutes are an Android feature. An iPhone only shows alerts while the app is open
/// (iOS gives sideloaded apps no push and no reliable background time), so the check is skipped there.
/// True on an iPhone or iPad.
bool get isIOS => defaultTargetPlatform == TargetPlatform.iOS;

bool get backgroundSupported => defaultTargetPlatform == TargetPlatform.android;

Future<void> _initPlugin() => _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
            requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false),
      ),
    );

/// Runs in its own isolate when Android wakes the app. Never throws: a failed check is simply tried again next time.
@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    WidgetsFlutterBinding.ensureInitialized();
    DartPluginRegistrant.ensureInitialized();
    try { await pollOnce(); } catch (_) {}
    try { await syncWidgetsInBackground(); } catch (_) {}
    return true;
  });
}

/// Call once at start-up (does nothing on iPhone).
Future<void> initBackground() async {
  if (!backgroundSupported) return;
  try { await Workmanager().initialize(callbackDispatcher); } catch (_) {}
}

/// Asks Android for permission to show notifications (Android 13 and newer ask the person). True when allowed.
Future<bool> askPermission() async {
  await _initPlugin();
  if (isIOS) {
    final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
    return await ios?.requestPermissions(alert: true, badge: true, sound: true) ?? false;
  }
  final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
  return await android?.requestNotificationsPermission() ?? true;
}

Future<void> startBackground() async {
  if (!backgroundSupported) return;
  try {
    await initBackground();
    await Workmanager().registerPeriodicTask(_task, _task,
        frequency: const Duration(minutes: 15), constraints: Constraints(networkType: NetworkType.connected));
  } catch (_) {}
}

Future<void> stopBackground() async {
  if (!backgroundSupported) return;
  try { await Workmanager().cancelByUniqueName(_task); } catch (_) {}
}

/// Background checks run while at least one paired, not revoked server has alerts switched on.
Future<void> syncBackground(List<ServerProfile> servers) async {
  // The same 15-minute check also refreshes the home-screen widget, so it runs when either needs it.
  if (servers.any((s) => s.alerts && !s.revoked) || await widgetEnabled()) {
    await startBackground();
  } else {
    await stopBackground();
  }
}

/// Refreshes the home-screen widget from the background check (only when the widget is switched on).
Future<void> syncWidgetsInBackground({PairingStore? store}) async {
  if (!await widgetEnabled()) return;
  final st = store ?? PairingStore();
  final servers = await st.loadAll();
  await syncWidgets(servers, activeId: await st.loadActive(), force: true);
}

/// One check of every server that has alerts on. Returns how many notifications were shown. Servers are asked at the
/// same time and one that is offline or refuses the token never stops the others. The first ever check of a server
/// only remembers where its log is, so pairing does not bury you in old alerts.
Future<int> pollOnce({PairingStore? store}) async {
  final st = store ?? PairingStore();
  final List<ServerProfile> all;
  try {
    all = [for (final s in await st.loadAll()) if (s.alerts && !s.revoked) s];
  } catch (_) {
    return 0;
  }
  final counts = await Future.wait([for (final s in all) _pollServer(st, s, all.length > 1)]);
  return counts.fold<int>(0, (a, b) => a + (b > 0 ? b : 0));
}

/// A wake-up from the panel (instant alerts, 0.38.0): check that one server now, exactly as the background check does.
/// When the panel cannot be reached at that moment (the phone is off Wi-Fi and the VPN), a short notice says there is
/// something new, so the alert is not missed; it is replaced, not repeated, and the real alert follows on the next check.
Future<void> pollForWake(String serverId, int seq, {PairingStore? store}) async {
  final st = store ?? PairingStore();
  final List<ServerProfile> on;
  try {
    on = [for (final s in await st.loadAll()) if (s.alerts && !s.revoked) s];
  } catch (_) {
    return;
  }
  final s = on.where((x) => x.id == serverId).firstOrNull;
  if (s == null) return;
  final shown = await _pollServer(st, s, on.length > 1);
  if (shown >= 0 || seq <= 0) return;
  final seen = await st.loadSeenEvent(s.id);
  if (seen != null && seq <= seen) return;
  try {
    await _initPlugin();
    await _plugin.show(id: noteId(s.id, 0), title: on.length > 1 ? '${s.name}: new alert' : 'New alert on ${s.name}',
        body: 'Open AdminPanel to see it.', notificationDetails: _details);
  } catch (_) {}
}

/// How many notifications were shown, or -1 when the panel could not be asked.
Future<int> _pollServer(PairingStore st, ServerProfile s, bool several) async {
  final p = s.pairing;
  final client = PanelClient(p.host, p.fingerprint, token: p.token);
  try {
    final seen = await st.loadSeenEvent(s.id);
    if (seen == null) {
      await st.saveSeenEvent(s.id, (await client.unreadCount()).latestSeq);
      return 0;
    }
    final page = await client.notifications(after: seen, forMe: true, limit: 50);
    final notes = composeNotes(page.items, serverId: s.id, serverName: several ? s.name : null);
    if (notes.isNotEmpty) {
      await _initPlugin();
      for (final n in notes) {
        await _plugin.show(id: n.id, title: n.title, body: n.body, notificationDetails: _details);
      }
    }
    await st.saveSeenEvent(s.id, nextSeen(page, seen));
    return notes.length;
  } catch (_) {
    return -1; // offline, or 401 (the app marks that server revoked the next time it is opened): try again next time
  } finally {
    client.close();
  }
}
