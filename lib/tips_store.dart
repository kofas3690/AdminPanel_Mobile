import 'package:flutter/foundation.dart';
import 'store.dart';

/// Help for new users (app 0.72.0; the web panel's page tours, panel 7.9.65): three welcome slides the first time the
/// app opens, a tip card at the top of the main screens the first time each is opened, and the "Set up this server"
/// list on the home screen (setup.dart). One switch turns tips and the list off (More, Tips and setup list). What has
/// been seen is kept on this phone, with the app's other settings.
class Tips extends ChangeNotifier {
  Tips._();
  static final Tips instance = Tips._();

  PairingStore? _store;
  bool loaded = false;
  bool _on = true;
  bool _welcomed = false;
  bool _setupHidden = false;
  final Set<String> _seen = {};

  bool get on => _on;
  bool get welcomed => _welcomed;
  bool get setupHidden => _setupHidden;
  bool seen(String screen) => _seen.contains(screen);
  bool shows(String screen) => loaded && _on && !_seen.contains(screen) && screenTips.containsKey(screen);

  /// Reads the saved choices. Never throws: what cannot be read counts as new (tips on, nothing seen).
  Future<void> load(PairingStore store) async {
    _store = store;
    _on = true;                                  // the defaults, in case nothing can be read
    _welcomed = false;
    _setupHidden = false;
    _seen.clear();
    try {
      _on = (await store.readSetting('tips_on')) != '0';
      _welcomed = (await store.readSetting('tips_welcomed')) == '1';
      _setupHidden = (await store.readSetting('tips_setup_hidden')) == '1';
      _seen
        ..clear()
        ..addAll(((await store.readSetting('tips_seen')) ?? '').split(',').where((s) => s.isNotEmpty));
    } catch (_) {}
    loaded = true;
    notifyListeners();
  }

  Future<void> _save(String key, String value) async {
    try {
      await _store?.writeSetting(key, value);
    } catch (_) {} // a choice that could not be saved holds for this run
  }

  Future<void> markSeen(String screen) async {
    if (!_seen.add(screen)) return;
    notifyListeners();
    await _save('tips_seen', _seen.take(100).join(','));
  }

  Future<void> markWelcomed() async {
    _welcomed = true;
    notifyListeners();
    await _save('tips_welcomed', '1');
  }

  Future<void> setOn(bool v) async {
    _on = v;
    notifyListeners();
    await _save('tips_on', v ? '1' : '0');
  }

  Future<void> setSetupHidden(bool v) async {
    _setupHidden = v;
    notifyListeners();
    await _save('tips_setup_hidden', v ? '1' : '0');
  }

  /// Show every tip again, and the setup list.
  Future<void> reset() async {
    _seen.clear();
    _on = true;
    _setupHidden = false;
    notifyListeners();
    await _save('tips_seen', '');
    await _save('tips_on', '1');
    await _save('tips_setup_hidden', '0');
  }
}

/// The tips of each screen: (title, text). Short, in plain words, about what is on that screen.
const Map<String, List<(String, String)>> screenTips = {
  'home': [
    ('Your server at a glance', 'Processor, memory, disk and network, live. Pull down to refresh. Tap the server\'s name at the top to switch servers.'),
    ('Alerts and more', 'The tabs at the bottom: Services, Alerts and Backups. More has everything else, like Performance, Uptime and the Hang guard.'),
  ],
  'performance': [
    ('Over time', 'Pick a range at the top. Touch a chart to read every chart at that moment, and double-tap to zoom in.'),
    ('Just one', 'The chips show one kind of chart only: CPU, memory, network, disks or containers.'),
  ],
  'uptime': [
    ('Uptime monitors', 'Each checks a website, a port or a machine. Tap one for its history, response times and its logs.'),
  ],
  'hangguard': [
    ('Hang guard', 'How the server\'s last boot ended, and three protections that keep it from freezing. Turn on everything recommended, unless you have a reason not to.'),
  ],
  'maintenance': [
    ('Maintenance', 'Before a reboot or other planned work, start a window: alerts are held and sent when it ends, if anything is still wrong.'),
    ('During updates', 'Updates can start a window by themselves, so their restarts do not page anyone.'),
  ],
  'logs': [
    ('Logs', 'Errors and warnings over time. Tap a bar to see just that time, or an entry for its details and everything around it.'),
  ],
  'more': [
    ('Everything else', 'Every screen of the app is here. Screens your account may not use, or that this server does not have, are left out.'),
  ],
};
