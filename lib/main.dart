import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'dashboard_page.dart';
import 'safety.dart';
import 'home_widget_sync.dart';
import 'instant.dart';
import 'notify.dart';
import 'pair_page.dart';
import 'servers.dart';
import 'servers_page.dart';
import 'store.dart';
import 'ui.dart';
import 'tips.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  await initInstant(); // instant alerts: must be listening before a wake-up is handed over
  if (isWakeStart(args)) return; // started in the background by a wake-up: check the server, show no screen
  unawaited(initBackground()); // never makes the first screen wait
  runApp(const App());
}

class App extends StatefulWidget {
  const App({super.key});
  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  final store = PairingStore();
  ThemeMode mode = ThemeMode.system;

  @override
  void initState() {
    super.initState();
    store.loadTheme().then((m) { if (mounted) setState(() => mode = m); }); // loadTheme never throws
  }

  Future<void> _setMode(ThemeMode m) async {
    setState(() => mode = m);
    await store.saveTheme(m);
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'AdminPanel',
        theme: buildTheme(AppColors.light, Brightness.light),
        darkTheme: buildTheme(AppColors.dark, Brightness.dark),
        themeMode: mode,
        builder: appBackground,
        debugShowCheckedModeBanner: false,
        home: Gate(store: store, mode: mode, onMode: _setMode),
      );
}

/// Shows the dashboard of the chosen server, the revoked screen when that server refused this phone,
/// or the pairing screen when no server is paired.
class Gate extends StatefulWidget {
  final PairingStore store;
  final ThemeMode mode;
  final Future<void> Function(ThemeMode) onMode;
  const Gate({super.key, required this.store, required this.mode, required this.onMode});
  @override
  State<Gate> createState() => _GateState();
}

class _GateState extends State<Gate> with WidgetsBindingObserver {
  late final ServerManager mgr = ServerManager(widget.store);
  late final Safety safety = Safety(widget.store);
  String? _screenKey; // which server (and pairing) is on screen; a change closes every page opened for the old one
  String? _alertKey; // which servers want background checks
  Timer? _widgetTimer; // widgets: fresh numbers every 15 s while the app is open
  bool _open = true;

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) => _open = s == AppLifecycleState.resumed;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    mgr.addListener(_changed);
    mgr.load();
    _widgetTimer = Timer.periodic(const Duration(seconds: widgetEverySeconds), (_) {
      if (_open && mgr.servers.isNotEmpty) unawaited(syncWidgets(List.of(mgr.servers), activeId: mgr.active?.id));
    });
    unawaited(safety.load()); // never throws; until it answers the check counts as ON
    Tips.instance.addListener(_tipsChanged); // 0.72.0: the welcome slides, then tips
    unawaited(Tips.instance.load(widget.store)); // never throws
  }

  void _tipsChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _widgetTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    mgr.removeListener(_changed);
    Tips.instance.removeListener(_tipsChanged);
    mgr.dispose();
    safety.dispose();
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    final p = mgr.active;
    final key = p == null ? '' : '${p.id}/${p.pairing.token.hashCode}';
    final changed = _screenKey != null && key != _screenKey;
    _screenKey = key;
    final ak = [for (final s in mgr.servers) if (s.alerts && !s.revoked) s.id].join(',');
    final first = _alertKey == null;
    final alertsChanged = !first && ak != _alertKey;
    _alertKey = ak;
    setState(() {});
    if (changed) {
      // Services, Updates or Alerts of the previous server must not stay on screen over the new one.
      WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) Navigator.of(context).popUntil((r) => r.isFirst); });
    }
    if (alertsChanged) unawaited(syncBackground(mgr.servers));
    if (first || alertsChanged) unawaited(syncInstant(List.of(mgr.servers))); // UnifiedPush wants a register() on every start
    // home-screen widget: now when the server list or the chosen server changed, otherwise the 15 s timer above
    unawaited(syncWidgets(List.of(mgr.servers), activeId: mgr.active?.id, force: changed || alertsChanged));
  }

  @override
  Widget build(BuildContext context) {
    if (!mgr.loaded) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final p = mgr.active;
    final t = Tips.instance;   // 0.72.0: three welcome slides the very first time, before the first pairing
    if (p == null && mgr.servers.isEmpty && t.loaded && t.on && !t.welcomed) return WelcomePage(onDone: () => t.markWelcomed());
    if (p == null) return PairPage(onPaired: (x) => mgr.tryAdd(x), check: (x) => mgr.plan(x.host, x.fingerprint).error, notice: mgr.loadError, onReset: mgr.loadError == null || mgr.loadError!.contains('newer version') ? null : mgr.resetStorage);
    if (p.revoked) return RevokedPage(manager: mgr, profile: p);
    return DashboardPage(
      // a different server, pairing or address (0.75.4: an edited or followed port) means a fresh page: old timers and client are disposed
      key: ValueKey('${p.id}/${p.pairing.token.hashCode}/${p.pairing.host}/${p.pairing.fingerprint}'),   // 0.75.6: and a proved new certificate
      profile: p,
      manager: mgr,
      safety: safety,
      mode: widget.mode,
      onMode: widget.onMode,
    );
  }
}
