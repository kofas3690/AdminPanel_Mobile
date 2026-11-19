import 'dart:ui' show DartPluginRegistrant;
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:workmanager/workmanager.dart';
import 'api.dart';
import 'models.dart';
import 'store.dart';

/// Alerts while the app is closed: Android runs this check about every 15 minutes (the system picks the exact time to
/// save battery), asks the panel what is new since the last alert this phone saw, and shows a notification.
/// The panel decides what this phone should hear about (its registered preferences); the app only shows titles.
const _task = 'adminpanel-alerts';
final _plugin = FlutterLocalNotificationsPlugin();
const _details = NotificationDetails(
  android: AndroidNotificationDetails('alerts', 'Server alerts',
      channelDescription: 'Problems found on your server', importance: Importance.high, priority: Priority.high),
);

Future<void> _initPlugin() => _plugin.initialize(
      settings: const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')),
    );

/// Runs in its own isolate when Android wakes the app. Never throws: a failed check is simply tried again next time.
@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    WidgetsFlutterBinding.ensureInitialized();
    DartPluginRegistrant.ensureInitialized();
    try { await pollOnce(); } catch (_) {}
    return true;
  });
}

/// Call once at start-up (Android only app).
Future<void> initBackground() async {
  try { await Workmanager().initialize(callbackDispatcher); } catch (_) {}
}

/// Asks Android for permission to show notifications (Android 13 and newer ask the person). True when allowed.
Future<bool> askPermission() async {
  await _initPlugin();
  final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
  return await android?.requestNotificationsPermission() ?? true;
}

Future<void> startBackground() async {
  await initBackground();
  await Workmanager().registerPeriodicTask(_task, _task,
      frequency: const Duration(minutes: 15), constraints: Constraints(networkType: NetworkType.connected));
}

Future<void> stopBackground() async {
  try { await Workmanager().cancelByUniqueName(_task); } catch (_) {}
}

/// One check. Returns how many notifications were shown. The first ever check only remembers where the log is,
/// so installing the app does not bury you in old alerts.
Future<int> pollOnce({PairingStore? store}) async {
  final st = store ?? PairingStore();
  final p = await st.load();
  if (p == null) return 0;
  final client = PanelClient(p.host, p.fingerprint, token: p.token);
  try {
    final seen = await st.loadSeenEvent();
    if (seen == null) {
      await st.saveSeenEvent((await client.unreadCount()).latestSeq);
      return 0;
    }
    final page = await client.notifications(after: seen, forMe: true, limit: 50);
    final notes = composeNotes(page.items);
    if (notes.isNotEmpty) {
      await _initPlugin();
      for (final n in notes) {
        await _plugin.show(id: n.id, title: n.title, body: n.body, notificationDetails: _details);
      }
    }
    await st.saveSeenEvent(nextSeen(page, seen));
    return notes.length;
  } on ApiError catch (e) {
    if (e.unauthorised) await stopBackground();   // pairing revoked: stop asking
    return 0;
  } finally {
    client.close();
  }
}
