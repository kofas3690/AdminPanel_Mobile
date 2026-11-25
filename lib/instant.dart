import 'dart:async';
import 'package:unifiedpush/unifiedpush.dart';
import 'api.dart';
import 'models.dart';
import 'notify.dart';
import 'profiles.dart';
import 'store.dart';
import 'version.dart';

/// Instant alerts (0.38.0, needs panel 6.48.0 and the free ntfy app). Android only.
///
/// The ntfy app is a UnifiedPush "distributor": it gives this app one private address per server. The address is sent to
/// that server's panel, which posts a tiny wake-up there ({"v": 1, "seq": N}, no alert text) the moment it records an alert
/// this phone wants. The ntfy app passes it on, Android starts this app in the background if it is closed (with the
/// `--unifiedpush-bg` argument, see main.dart), and the app checks that server at once, exactly as the 15-minute check does.
/// That check keeps running as a backup. Without ntfy, or with an older panel, nothing changes.
const ntfyApp = 'io.heckel.ntfy';

bool isWakeStart(List<String> args) => args.contains('--unifiedpush-bg');

/// Call once before runApp, and in a background start before anything else. Never throws.
Future<void> initInstant() async {
  if (!backgroundSupported) return;
  try {
    await UnifiedPush.initialize(
      onNewEndpoint: _onNewEndpoint,
      onRegistrationFailed: _onRegistrationFailed,
      onUnregistered: _onUnregistered,
      onMessage: _onMessage,
    ).timeout(const Duration(seconds: 5));
  } catch (_) {}
}

/// Registers every server that has "Alerts while the app is closed" on, and unregisters the others. Run at start-up and
/// whenever that switch changes. Never throws.
Future<void> syncInstant(List<ServerProfile> servers, {PairingStore? store}) async {
  if (!backgroundSupported) return;
  final st = store ?? PairingStore();
  try {
    final want = [for (final s in servers) if (s.alerts && !s.revoked) s.id];
    final had = await st.loadInstantIds();
    for (final id in had) {
      if (!want.contains(id)) {
        try { await UnifiedPush.unregister(id); } catch (_) {}
        await st.saveInstantEndpoint(id, null);
      }
    }
    if (want.isEmpty || !await _useDistributor()) {
      await st.saveInstantIds(const []);
      return;
    }
    for (final id in want) {
      try { await UnifiedPush.register(instance: id); } catch (_) {}
    }
    await st.saveInstantIds(want);
  } catch (_) {}
}

/// Uses the saved or default distributor; otherwise ntfy when it is installed (or the only one there is).
Future<bool> _useDistributor() async {
  try {
    if (await UnifiedPush.tryUseCurrentOrDefaultDistributor()) return true;
    final all = await UnifiedPush.getDistributors();
    if (all.isEmpty) return false;
    await UnifiedPush.saveDistributor(all.contains(ntfyApp) ? ntfyApp : all.first);
    return true;
  } catch (_) {
    return false;
  }
}

Future<ServerProfile?> _server(PairingStore st, String id) async {
  try {
    return (await st.loadAll()).where((s) => s.id == id && s.alerts && !s.revoked).firstOrNull;
  } catch (_) {
    return null;
  }
}

/// The ntfy app made (or changed) the address for one server: give it to that server's panel.
void _onNewEndpoint(PushEndpoint endpoint, String instance) {
  unawaited(_tellPanel(instance, endpoint.url));
}

Future<void> _tellPanel(String id, String? url) async {
  final st = PairingStore();
  final s = await _server(st, id);
  if (s == null) return;
  if (url != null && await st.loadInstantEndpoint(id) == url) return; // the panel already has it (every start registers again)
  final p = s.pairing;
  final client = PanelClient(p.host, p.fingerprint, token: p.token);
  try {
    if (url != null && (await client.myDevice()).panelCanInstant) {
      await client.registerDevice(appVersion, provider: 'unifiedpush', endpoint: url);
      await st.saveInstantEndpoint(id, url);
    } else {
      await client.registerDevice(appVersion); // an older panel, or the address is gone: back to the 15-minute check
      await st.saveInstantEndpoint(id, null);
    }
  } catch (_) {
    // offline, or the panel refused the address: the 15-minute check still works, and the next start tries again
  } finally {
    client.close();
  }
}

void _onRegistrationFailed(FailedReason reason, String instance) {}

void _onUnregistered(String instance) {
  unawaited(_tellPanel(instance, null));
}

/// A wake-up from the panel: check that server now.
void _onMessage(PushMessage message, String instance) {
  final Object content = message.content;
  unawaited(pollForWake(instance, wakeSeq(content)));
}
