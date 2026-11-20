import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'health.dart';
import 'models.dart' show formatUptime;
import 'profiles.dart';
import 'servers.dart';
import 'servers_page.dart' show statusColor;
import 'ui.dart';

/// Every paired server on one screen, worst first. Each server is asked once, all at the same time; one that fails
/// or is slow shows as unreachable and never holds up the rest. Nothing is saved: it is a live look.
class FleetPage extends StatefulWidget {
  final ServerManager manager;
  const FleetPage({super.key, required this.manager});
  @override
  State<FleetPage> createState() => _FleetPageState();
}

class _FleetPageState extends State<FleetPage> {
  List<FleetEntry> entries = [];
  bool loading = true;
  int _gen = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<FleetEntry> _one(ServerProfile s) async {
    if (s.revoked) return FleetEntry(s, problem: 'revoked');
    final c = PanelClient(s.pairing.host, s.pairing.fingerprint, token: s.pairing.token);
    try {
      final d = await c.summary();
      return FleetEntry(s, summary: d, health: healthScore(d));
    } on ApiError catch (e) {
      return FleetEntry(s, problem: e.unauthorised ? 'revoked' : 'offline');
    } catch (_) {
      return FleetEntry(s, problem: 'offline');
    } finally {
      c.close();
    }
  }

  Future<void> _load() async {
    final gen = ++_gen;
    if (mounted) setState(() => loading = true);
    List<FleetEntry> got;
    try {
      got = await Future.wait([for (final s in List.of(widget.manager.servers)) _one(s)]);
    } catch (_) {
      got = [for (final s in widget.manager.servers) FleetEntry(s, problem: 'offline')];
    }
    if (!mounted || gen != _gen) return;
    setState(() { entries = sortFleet(got); loading = false; });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Scaffold(
      appBar: AppBar(title: const Text('Fleet overview')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 28), children: [
          Padding(padding: const EdgeInsets.fromLTRB(4, 0, 4, 12), child: Text(loading && entries.isEmpty ? 'Checking every server...' : fleetHeadline(entries), style: TextStyle(color: c.ink, fontSize: 17, fontWeight: FontWeight.w800))),
          if (entries.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 12), child: Row(children: [
            _count(context, entries.where((e) => e.reachable && e.health!.score >= 85).length, 'Healthy', c.ok),
            const SizedBox(width: 8),
            _count(context, entries.where((e) => e.reachable && e.health!.score < 85).length, 'Warning', c.warn),
            const SizedBox(width: 8),
            _count(context, entries.where((e) => !e.reachable).length, 'Offline', c.muted),
          ])),
          if (loading && entries.isEmpty) const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())),
          for (final e in entries) _card(context, e),
          if (entries.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text('The score is a summary worked out on this phone from alerts, disk, memory, backup and restart state. Open a server to see the details. Pull down to refresh.', style: TextStyle(color: c.muted, fontSize: 12.5))),
        ]),
      ),
    );
  }

  Widget _count(BuildContext context, int n, String label, Color color) => Expanded(child: Panel(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(children: [
          Text('$n', style: TextStyle(color: color, fontSize: 20, fontWeight: FontWeight.w800)),
          Text(label, style: TextStyle(color: context.c.muted, fontSize: 12)),
        ]),
      ));

  Widget _card(BuildContext context, FleetEntry e) {
    final c = context.c;
    final s = e.server;
    final h = e.health;
    final col = h == null ? c.bad : statusColor(context, h.level);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () { Navigator.pop(context); widget.manager.select(s.id); },
        child: Panel(
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            IconBadge(s.iconData, s.tint),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.ink, fontWeight: FontWeight.w700, fontSize: 15.5)),
              const SizedBox(height: 2),
              Text(e.reachable ? '${e.summary!.os}${e.summary!.os.isEmpty ? '' : ' - '}up ${formatUptime(e.summary!.uptime)}' : e.problem == 'revoked' ? 'This phone was signed out. Open it to pair again.' : 'Not reachable right now', style: TextStyle(color: c.muted, fontSize: 12.5)),
              if (h != null && h.reasons.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(h.reasons.take(3).join('. '), style: TextStyle(color: c.muted, fontSize: 12.5))),
            ])),
            const SizedBox(width: 8),
            Pill(h == null ? (e.problem == 'revoked' ? 'Signed out' : 'Offline') : '${h.score} ${h.word}', col),
          ]),
        ),
      ),
    );
  }
}
