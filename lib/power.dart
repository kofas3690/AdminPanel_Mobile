import 'models.dart';

/// Restart and shut down (panel 6.93.0, contract section 38). Tolerant parsers: an odd field is "unknown", never invented.

/// What the server says about its own power right now.
class PowerState {
  final String host; // the server's own name: what has to be typed
  final bool allowed; // the web switch: phones may do it directly
  final bool canNow; // this phone may restart or shut down at once
  final bool canRequest; // this phone may ask for an approval instead
  final String updateRunning; // a running apt or dpkg process, or ''
  final bool rebootRequired;
  final List<(int, String)> pending; // power requests waiting for approval: (id, 'reboot' | 'poweroff')
  const PowerState({required this.host, this.allowed = false, this.canNow = false, this.canRequest = false, this.updateRunning = '', this.rebootRequired = false, this.pending = const []});

  bool get busy => updateRunning.isNotEmpty;
  bool waiting(String action) => pending.any((p) => p.$2 == action);

  static PowerState? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null) return null;
    final host = d['host'];
    if (host is! String || host.isEmpty || host.length > 253) return null;
    final p = <(int, String)>[];
    final raw = d['pending'];
    if (raw is List) {
      for (final e in raw) {
        if (e is Map && e['id'] is int && powerActions.contains(e['action'])) p.add((e['id'] as int, e['action'] as String));
        if (p.length >= 10) break;
      }
    }
    final u = d['update_running'];
    return PowerState(
      host: host, allowed: d['allowed'] == true, canNow: d['can_now'] == true, canRequest: d['can_request'] == true,
      updateRunning: u is String && u.length <= 60 ? u : '', rebootRequired: d['reboot_required'] == true, pending: p,
    );
  }
}

/// The answer to a restart or shut down that has started.
class PowerStarted {
  final String action, host, message;
  const PowerStarted({required this.action, required this.host, required this.message});

  static PowerStarted? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || !powerActions.contains(d['action']) || d['host'] is! String) return null;
    final m = d['message'];
    return PowerStarted(action: d['action'] as String, host: d['host'] as String, message: m is String && m.isNotEmpty && m.length <= 300 ? m : '');
  }
}

const powerActions = ['reboot', 'poweroff'];

/// "Restart" or "Shut down", in the words the screen shows.
String powerWord(String action) => action == 'poweroff' ? 'Shut down' : 'Restart';

/// What happens, in plain sentences, before the person types the name.
List<String> powerImpacts(String action, String host) => [
      if (action == 'reboot') '$host restarts right now. Every service stops for a few minutes and everyone signed in is cut off.'
      else '$host shuts down right now. Every service stops and everyone signed in is cut off.',
      if (action == 'reboot') 'It comes back by itself. This app loses the connection until it does.'
      else 'It does NOT come back by itself. To start it again you need your provider\'s console or the power button. This app cannot start it.',
      'Nothing starts while a software update is running.',
      'The panel records it, with this phone.',
    ];
