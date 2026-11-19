import 'dart:async';
import 'package:flutter/material.dart';
import 'api.dart';
import 'dashboard_page.dart';
import 'models.dart';
import 'notify.dart';
import 'pair_page.dart';
import 'store.dart';
import 'ui.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  unawaited(initBackground());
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
    store
        .loadTheme()
        .then((m) {
          if (mounted) setState(() => mode = m);
        })
        .catchError((Object _) {});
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
    debugShowCheckedModeBanner: false,
    home: Gate(store: store, mode: mode, onMode: _setMode),
  );
}

/// Shows the dashboard when paired, the pairing screen otherwise.
class Gate extends StatefulWidget {
  final PairingStore store;
  final ThemeMode mode;
  final Future<void> Function(ThemeMode) onMode;
  const Gate({
    super.key,
    required this.store,
    required this.mode,
    required this.onMode,
  });
  @override
  State<Gate> createState() => _GateState();
}

class _GateState extends State<Gate> {
  PairingStore get store => widget.store;
  Pairing? pairing;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_loadPairing());
  }

  Future<void> _loadPairing() async {
    Pairing? loaded;
    try {
      loaded = await store.load().timeout(const Duration(seconds: 5));
    } catch (_) {
      loaded = null;
    }
    if (mounted) {
      setState(() {
        pairing = loaded;
        loading = false;
      });
    }
  }

  Future<void> _paired(Pairing p) async {
    await store.save(p);
    if (mounted) setState(() => pairing = p);
  }

  Future<void> _forget() async {
    await store.clear();
    if (mounted) {
      setState(() => pairing = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final p = pairing;
    if (p == null) return PairPage(onPaired: _paired);
    return DashboardPage(
      pairing: p,
      client: PanelClient(p.host, p.fingerprint, token: p.token),
      onForget: _forget,
      mode: widget.mode,
      onMode: widget.onMode,
    );
  }
}
