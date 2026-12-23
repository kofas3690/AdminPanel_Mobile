import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'backups.dart' show newIdempotencyKey;
import 'confirm.dart';
import 'fleet.dart';
import 'fleet_schedule.dart';
import 'clock.dart' show clockFar;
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
  // Update all behind (app 0.45.1): one server after another, each updating itself; stops at the first failure.
  List<String> batch = []; // server ids, in order
  int batchAt = -1; // the one being updated now; -1 when no batch runs
  bool batchStop = false; // "Stop after this server"
  String batchNote = ''; // how the last batch ended
  bool _gone = false;

  @override
  void dispose() {
    _gone = true; // a running batch starts no further server; the one updating now goes on by itself
    _poll?.cancel();
    super.dispose();
  }

  bool get batchRunning => batchAt >= 0;

  /// The servers that "Update all behind" would update: reachable, behind, and this phone may update them.
  List<FleetEntry> _updatable(String newest) => [
        for (final e in entries)
          if (e.reachable && e.update != null && panelBehind(e.update, newest) && e.update!.canUpdate && !(runs[e.server.id]?.running ?? false)) e
      ];

  Future<void> _updateAll(String newest) async {
    final list = _updatable(newest);
    if (list.isEmpty || batchRunning) return;
    final names = list.map((e) => e.server.name).join(', ');
    final guard = Guard(safety: widget.safety, serverName: '${list.length} servers', hostname: 'update all', fresh: () async => null);
    final ok = await confirmAction(context, guard, ConfirmSpec(
      title: 'Update ${list.length} server${list.length == 1 ? '' : 's'}?', action: 'Update all', typeToConfirm: true,
      authReason: 'Update ${list.length} servers',
      impacts: [
        'One after another: $names.',
        'Each refreshes its package lists, then installs all its updates, AdminPanel included. Its panel restarts; services may restart too.',
        'It stops at the first one that fails. Keep this screen open: if you leave it, the server being updated finishes by itself, but the next is not started.',
      ],
    ));
    if (!ok || !mounted) return;
    setState(() { batch = [for (final e in list) e.server.id]; batchAt = 0; batchStop = false; batchNote = ''; });
    String note = '';
    for (var i = 0; i < batch.length; i++) {
      if (_gone) return;
      if (batchStop) { note = 'Stopped after $i of ${batch.length}.'; break; }
      FleetEntry? e;
      for (final x in entries) {
        if (x.server.id == batch[i]) e = x;
      }
      if (e == null || e.update == null) continue;
      setState(() => batchAt = i);
      final r = await _updateOne(e);
      if (_gone) return;
      if (r != 'done') { note = '${e.server.name}: $r Stopped there; the others were not started.'; break; }
      if (i == batch.length - 1) note = 'All ${batch.length} updated.';
    }
    if (!mounted) return;
    setState(() { batchAt = -1; batchNote = note; });
    unawaited(_load());
  }

  /// Starts one server's update and follows it to the end. Returns 'done', or why it did not finish.
  Future<String> _updateOne(FleetEntry e) async {
    final s = e.server;
    final key = _keys[s.id] ??= newIdempotencyKey();
    var c = _client(s);
    try {
      await c.runPanelUpdate(key, e.update!.host);
      _keys.remove(s.id);
    } on ApiError catch (err) {
      if (err.status != 0) _keys.remove(s.id);
      return err.message;
    } catch (_) {
      return 'Could not reach it.';
    } finally {
      c.close();
    }
    if (mounted) setState(() => runs[s.id] = const SelfRun(state: 'running', words: 'Starting'));
    final until = DateTime.now().add(const Duration(minutes: 45));
    while (DateTime.now().isBefore(until)) {
      await Future<void>.delayed(const Duration(seconds: 4));
      if (_gone) return 'left';
      c = _client(s);
      try {
        final r = await c.panelUpdateRun().timeout(const Duration(seconds: 8));
        if (mounted) setState(() => runs[s.id] = r);
        if (r.state == 'done') return 'done';
        if (r.state == 'failed') return r.error.isEmpty ? 'The update failed.' : r.error;
      } catch (_) {
        // restarting, or briefly unreachable: ask again
      } finally {
        c.close();
      }
    }
    return 'It did not finish within 45 minutes. Look at its Updates screen.';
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

  List<Widget> _batchParts(BuildContext context, String newest) {
    final c = context.c;
    if (batchRunning) {
      String name = '';
      for (final e in entries) {
        if (e.server.id == batch[batchAt]) name = e.server.name;
      }
      return [Padding(padding: const EdgeInsets.only(bottom: 12), child: Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
          const SizedBox(width: 10),
          Expanded(child: Text('Updating ${batchAt + 1} of ${batch.length}: $name', style: TextStyle(color: c.ink, fontWeight: FontWeight.w700))),
        ]),
        const SizedBox(height: 6),
        Text(batchStop ? 'Stopping after this server.' : 'Keep this screen open until all are done.', style: TextStyle(color: c.muted, fontSize: 12.5)),
        if (!batchStop) TextButton(onPressed: () => setState(() => batchStop = true), child: const Text('Stop after this server')),
      ])))];
    }
    final n = _updatable(newest).length;
    return [
      if (batchNote.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(batchNote, style: TextStyle(color: c.muted, fontSize: 12.5, fontWeight: FontWeight.w600))),
      if (n >= 2) Padding(padding: const EdgeInsets.only(bottom: 12), child: FilledButton.tonalIcon(
          onPressed: () => _updateAll(newest), icon: const Icon(Icons.system_update_alt_rounded, size: 18), label: Text('Update all behind ($n)'))),
    ];
  }

  /// Scheduled updates of the servers this server manages (panel 6.64.0): what is set, the next run, the last result.
  List<Widget> _scheduleParts(BuildContext context, FleetEntry e) {
    final s = e.schedule;
    if (s == null || !s.relevant || !e.reachable) return const [];
    final c = context.c;
    final lines = <String>[
      'Scheduled updates of its servers: ${s.headline}',
      if (s.enabled && s.next != null) 'Next: ${scheduleWhen(s.next!)} (your time)',
      if (s.batchRunning) s.batchLine,
      if (!s.batchRunning && s.lastAt != null) 'Last run ${scheduleWhen(s.lastAt!)}: ${s.lastNote}',
      if (s.machines == 0) 'No servers on its remote list yet, so it does nothing.',
    ];
    return [
      Padding(padding: const EdgeInsets.only(top: 8), child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => _editSchedule(e),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.event_repeat_rounded, size: 18, color: s.enabled ? c.brand : c.muted),
          const SizedBox(width: 8),
          Expanded(child: Text(lines.join('\n'), style: TextStyle(color: c.muted, fontSize: 12.5, height: 1.35))),
        ]),
      )),
    ];
  }

  /// Change it (administrators on a full phone); everyone else sees why not.
  Future<void> _editSchedule(FleetEntry e) async {
    final s = e.schedule!;
    final c0 = _client(e.server);
    bool may = false;
    try { may = (await c0.capabilities()).fleetSchedule; } catch (_) {} finally { c0.close(); }
    if (!mounted) return;
    if (!may) { _say('Only an administrator on a full phone can change the schedule of ${e.server.name}.'); return; }
    var on = s.enabled, day = s.day, time = s.time;
    final saved = await showAppSheet<bool>(context: context, showDragHandle: true, isScrollControlled: true, builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => Padding(
        padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Scheduled updates: ${e.server.name}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text('At this time, its servers that are behind, on its remote list and allowed are updated one after another; it stops at the first that fails. Times are ${e.server.name}\'s${s.tz.isEmpty ? '' : ' (${s.tz})'}.',
              style: TextStyle(color: ctx.c.muted, fontSize: 13)),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('On'), value: on, onChanged: (v) => setS(() => on = v)),
          DropdownButtonFormField<String>(
            initialValue: day, decoration: const InputDecoration(labelText: 'Day'),
            items: [for (final d in scheduleDays) DropdownMenuItem(value: d, child: Text(scheduleDayNames[d]!))],
            onChanged: (v) => setS(() => day = v ?? day)),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            icon: const Icon(Icons.schedule_rounded, size: 18), label: Text('Time: $time'),
            onPressed: () async {
              final p = time.split(':');
              final t = await showTimePicker(context: ctx, initialTime: TimeOfDay(hour: int.parse(p[0]), minute: int.parse(p[1])),
                  builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true), child: child!));
              if (t != null) setS(() => time = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}');
            }),
          const SizedBox(height: 14),
          Row(children: [
            const Spacer(),
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            const SizedBox(width: 8),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
          ]),
        ]),
      ),
    ));
    if (saved != true || !mounted) return;
    final key = _keys['sch:${e.server.id}'] ??= newIdempotencyKey();
    final c = _client(e.server);
    try {
      await c.setFleetSchedule(key, enabled: on, day: day, time: time);
      _keys.remove('sch:${e.server.id}');
      _say(on ? 'Scheduled: ${scheduleDayNames[day]} at $time.' : 'Scheduled updates switched off.');
      unawaited(_load());
    } on ApiError catch (err) {
      if (err.status != 0) _keys.remove('sch:${e.server.id}');
      _say(err.message);
    } catch (_) {
      _say('Could not reach ${e.server.name}.');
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
    final clockOff = entries.where((e) => e.clockLine != null).length;
    final diskLine = diskSoonLine(entries); // 0.76.13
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
          if (clockOff > 0)
            Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(
                '$clockOff server${clockOff == 1 ? ' has a clock' : 's have clocks'} that ${clockOff == 1 ? 'is' : 'are'} wrong or more than ${clockFar ~/ 60} minutes from this phone\'s. Sign-in codes fail there.',
                color: c.warn)),
          if (diskLine != null)
            Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(diskLine, color: c.warn)),
          ..._batchParts(context, newest),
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
    if (u != null && e.reachable && panelBehind(u, newest) && !(r?.running ?? false) && !batchRunning) {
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
              if (e.reachable && e.summary!.diskFullWords != null) Padding(padding: const EdgeInsets.only(top: 6), child: Row(children: [   // 0.76.13
                Icon(Icons.storage_rounded, size: 18, color: c.warn),
                const SizedBox(width: 8),
                Expanded(child: Text('Disk ${e.summary!.diskFullWords!}', style: TextStyle(color: c.warn, fontSize: 12.5, fontWeight: FontWeight.w600))),
              ])),
              ..._updateParts(context, e, newest),
              if (e.clockLine != null) Padding(padding: const EdgeInsets.only(top: 6), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.update_disabled_rounded, size: 18, color: c.warn),
                const SizedBox(width: 8),
                Expanded(child: Text('${e.clockLine!}. Sign-in codes fail there: open it, then More, Clock.', style: TextStyle(color: c.warn, fontSize: 12.5, fontWeight: FontWeight.w600))),
              ])),
              ..._scheduleParts(context, e),
            ])),
            const SizedBox(width: 8),
            Pill(h == null ? (e.problem == 'revoked' ? 'Signed out' : 'Offline') : '${h.score} ${h.word}', col),
          ]),
        ),
      ),
    );
  }
}
