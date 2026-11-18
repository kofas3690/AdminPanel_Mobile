import 'package:flutter/material.dart';
import 'api.dart';
import 'dashboard_page.dart';
import 'models.dart';
import 'pair_page.dart';
import 'store.dart';
import 'ui.dart';

void main() => runApp(const App());

class App extends StatelessWidget {
  const App({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'AdminPanel',
        theme: buildTheme(),
        themeMode: ThemeMode.light,
        debugShowCheckedModeBanner: false,
        home: const Gate(),
      );
}

/// Shows the dashboard when paired, the pairing screen otherwise.
class Gate extends StatefulWidget {
  const Gate({super.key});
  @override
  State<Gate> createState() => _GateState();
}

class _GateState extends State<Gate> {
  final store = PairingStore();
  Pairing? pairing;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    store.load().then((p) => setState(() { pairing = p; loading = false; }));
  }

  Future<void> _paired(Pairing p) async { await store.save(p); setState(() => pairing = p); }
  Future<void> _forget() async { await store.clear(); setState(() => pairing = null); }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final p = pairing;
    if (p == null) return PairPage(onPaired: _paired);
    return DashboardPage(
      pairing: p,
      client: PanelClient(p.host, p.fingerprint, token: p.token),
      onForget: _forget,
    );
  }
}
