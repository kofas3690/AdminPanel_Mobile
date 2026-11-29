import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'backups.dart' show newIdempotencyKey;
import 'confirm.dart';
import 'fleet.dart';
import 'health.dart';
import 'models.dart' show formatUptime;
import 'panel_update.dart';
import 'profiles.dart';
import 'safety.dart';
import 'servers.dart';
import 'servers_page.dart' show statusColor;
import 'ui.dart';

/// Every paired server on one screen, worst first. Each server is asked once, all at the same time; one that fails
/// or is slow shows as unreachable and never holds up the rest. Nothing is saved: it is a live look.
class FleetPage extends StatefulWidget {
  final ServerManager manager;
  final Safety safety;
  const FleetPage({super.key, required this.manager, required this.safety});
  @override
  State<FleetPage> createState() => _FleetPageState();
}

class _FleetPageState extends State<FleetPage> {
  List<FleetEntry> entries = [];
  bool loading = true;
  int _gen = 0;
  final Map<String, SelfRun> runs = {}; // server id -> the update started from here (panel 6.62.0)
  final Map<String, String> _keys = {}; // server id -> Idempotency-Key, kept for a retry of the same start
  Timer? _poll;

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  PanelClient _client(ServerProfile s) => PanelClient(s.pairing.host, s.pairing.fingerprint, token: s.pairing.token);

  void _say(String m) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  /// Update a server that is behind (panel 6.62.0): it refreshes its package lists and installs its updates by itself.
  Future<void> _update(FleetEntry e) async {
    final s = e.server, u = e.update!;
    final guard = Guard(
      safety: widget.safety, serverName: s.name, hostname: u.host.isNotEmpty ? u.host : s.name,
      fresh: () async {
        final c = _client(s);
        try { return await c.capabilities(); } catch (_) { return null; } finally { c.close(); }
      },
    );
    final ok = await confirmAction(context, guard, ConfirmSpec(
      title: 'Update ${s.name}?', action: 'Update', typeToConfirm: true, authReason: 'Update ${s.name}',
      impacts: [
        'It refreshes its package lists, then installs all its updates, AdminPanel included${newestOf(u)}.',
        'Its panel restarts during the install; services may restart too.',
        'It goes on by itself if you close the app. A failed refresh installs nothing.',
      ],
      needs: (c) => c.updatesRun,
    ));
    if (!ok || !mounted) return;
    final key = _keys[s.id] ??= newIdempotencyKey();
    final c = _client(s);
    try {
      await c.runPanelUpdate(key, u.host);
      _keys.remove(s.id);
      setState(() => runs[s.id] = const SelfRun(state: 'running', words: 'Starting'));
      _say('Updating ${s.name}. It goes on if you close the app.');
      _pollSoon();
    } on ApiError catch (err) {
      _say(err.message);
      if (err.status != 0) _keys.remove(s.id); // a real answer: the next tap is a new request
    } catch (_) {
      _say('Could not reach ${s.name}.');
    } finally {
      c.close();
    }
  }

  String newestOf(PanelUpdate u) => u.latest.isNotEmpty ? ' (${u.latest})' : '';

  /// The server wants an approval first: ask for one, as on its Updates screen.
  Future<void> _askApproval(FleetEntry e) async {
    final key = _keys['ap:${e.server.id}'] ??= newIdempotencyKey();
    final c = _client(e.server);
    try {
      await c.requestApproval(key, 'updates_install', note: 'From Fleet overview: AdminPanel ${e.update?.latest ?? ''}');
      _keys.remove('ap:${e.server.id}');
      _say('Approval requested. A second administrator approves it in Approvals.');
    } on ApiError catch (err) {
      _say(err.message);
    } catch (_) {
      _say('Could not reach ${e.server.name}.');
    } finally {
      c.close();
    }
  }

  void _pollSoon() {
    _poll?.cancel();
    _poll = Timer(const Duration(seconds: 4), _pollRuns);
  }

  /// Asks each server that is updating how it is going. The panel restarts during the install, so a failed ask just waits.
  Future<void> _pollRuns() async {
    final ids = [for (final r in runs.entries) if (r.value.running) r.key];
    if (ids.isEmpty) return;
    var finished = false;
    for (final id in ids) {
      FleetEntry? e;
      for (final x in entries) {
        if (x.server.id == id) e = x;
      }
      if (e == null) continue;
      final c = _client(e.server);
      try {
        final r = await c.panelUpdateRun().timeout(const Duration(seconds: 8));
        if (!mounted) return;
        setState(() => runs[id] = r);
        if (!r.running) finished = true;
      } catch (_) {
        // restarting, or briefly unreachable: ask again
      } finally {
        c.close();
      }
    }
    if (!mounted) return;
    if (finished) unawaited(_load());
    if (runs.values.any((r) => r.running)) _pollSoon();
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final gen = ++_gen;
    if (mounted) setState(() => loading = true);
    List<FleetEntry> got;
    try {
      got = await loadFleet(List.of(widget.manager.servers));
    } catch (_) {
      got = [for (final s in widget.manager.servers) FleetEntry(s, problem: 'offline')];
    }
    if (!mounted || gen != _gen) return;
    setState(() {
      entries = sortFleet(got);
      loading = false;
      for (final e in got) {
        final r = e.update?.run;
        if (r != null && r.state != 'none' && !(runs[e.server.id]?.running ?? false)) runs[e.server.id] = r;
      }
    });
    if (runs.values.any((r) => r.running)) _pollSoon();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final newest = newestPanel(entries.map((e) => e.update));
    final behind = entries.where((e) => panelBehind(e.update, newest)).length;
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
          if (behind > 0)
            Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(
                '$behind server${behind == 1 ? ' runs' : 's run'} an older AdminPanel than $newest. Update now updates one where you may; otherwise open it and go to Updates.',
                color: c.warn)),
          if (loading && entries.isEmpty) const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())),
          for (final e in entries) _card(context, e, newest),
          if (entries.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text('The score is a summary worked out on this phone from alerts, disk, memory, backup and restart state. Open a server to see the details. Pull down to refresh.', style: TextStyle(color: c.muted, fontSize: 12.5))),
        ]),
      ),
    );
  }

  /// Update now / Ask for approval on a server that is behind, and how an update started from a phone is going.
  List<Widget> _updateParts(BuildContext context, FleetEntry e, String newest) {
    final c = context.c;
    final u = e.update;
    final r = runs[e.server.id];
    final out = <Widget>[];
    if (r != null && r.state != 'none') {
      out.add(Padding(padding: const EdgeInsets.only(top: 6), child: Row(children: [
        if (r.running) const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
        if (r.running) const SizedBox(width: 8),
        Expanded(child: Text(r.line, style: TextStyle(color: r.state == 'failed' ? c.bad : r.state == 'done' ? c.ok : c.muted, fontSize: 12.5, fontWeight: FontWeight.w600))),
      ])));
      if (r.state == 'failed' && r.tail.isNotEmpty) {
        out.add(Container(
          margin: const EdgeInsets.only(top: 6), padding: const EdgeInsets.all(8), width: double.infinity,
          decoration: BoxDecoration(color: c.code, borderRadius: BorderRadius.circular(10)),
          child: SelectableText(r.tail.join('\n'), style: TextStyle(fontFamily: 'monospace', fontSize: 10.5, color: c.ink)),
        ));
      }
    }
    if (u != null && e.reachable && panelBehind(u, newest) && !(r?.running ?? false)) {
      if (u.canUpdate) {
        out.add(Padding(padding: const EdgeInsets.only(top: 8), child: FilledButton.tonalIcon(
            onPressed: () => _update(e), icon: const Icon(Icons.system_update_alt_rounded, size: 18), label: const Text('Update now'))));
      } else if (u.needsApproval) {
        out.add(Padding(padding: const EdgeInsets.only(top: 8), child: OutlinedButton.icon(
            onPressed: () => _askApproval(e), icon: const Icon(Icons.how_to_reg_rounded, size: 18), label: const Text('Ask for approval to update'))));
      }
    }
    return out;
  }

  Widget _count(BuildContext context, int n, String label, Color color) => Expanded(child: Panel(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(children: [
          Text('$n', style: TextStyle(color: color, fontSize: 20, fontWeight: FontWeight.w800)),
          Text(label, style: TextStyle(color: context.c.muted, fontSize: 12)),
        ]),
      ));

  Widget _card(BuildContext context, FleetEntry e, String newest) {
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
              if (e.update != null && e.update!.current.isNotEmpty)
                Padding(padding: const EdgeInsets.only(top: 4), child: Text(
                    panelBehind(e.update, newest) ? 'AdminPanel ${e.update!.current} - behind $newest' : 'AdminPanel ${e.update!.current}',
                    style: TextStyle(color: panelBehind(e.update, newest) ? c.warn : c.muted, fontSize: 12.5, fontWeight: panelBehind(e.update, newest) ? FontWeight.w700 : FontWeight.w400))),
              if (h != null && h.reasons.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(h.reasons.take(3).join('. '), style: TextStyle(color: c.muted, fontSize: 12.5))),
              ..._updateParts(context, e, newest),
            ])),
            const SizedBox(width: 8),
            Pill(h == null ? (e.problem == 'revoked' ? 'Signed out' : 'Offline') : '${h.score} ${h.word}', col),
          ]),
        ),
      ),
    );
  }
}
