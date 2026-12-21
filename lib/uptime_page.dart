import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'backups.dart' show newIdempotencyKey;
import 'confirm.dart';
import 'journal_page.dart';
import 'safety.dart';
import 'ui.dart';
import 'uptime.dart';
import 'tips.dart';

/// Uptime monitors (panel 7.9.42, the web's Uptime page; app 0.65.0): the list with each monitor's heartbeat bar, and a
/// monitor's own screen with its uptime and response-time chart. Administrators on a full phone check now, pause and
/// resume; adding, editing and removing stay on the web. Panel 7.9.50 (app 0.68.0): maintenance windows, listed above the
/// monitors; administrators start one now (for some or all monitors) and end one early.

Color _tone(BuildContext context, String t) {
  final c = context.c;
  return switch (t) { 'ok' => c.ok, 'bad' => c.bad, 'warn' => c.warn, 'info' => maintBlue, _ => c.muted };
}

const maintBlue = Color(0xFF3B82F6); // the web's colour for maintenance

String _clock(int t) {
  final d = DateTime.fromMillisecondsSinceEpoch(t * 1000), now = DateTime.now();
  String two(int n) => n.toString().padLeft(2, '0');
  final hm = '${two(d.hour)}:${two(d.minute)}';
  if (d.year == now.year && d.month == now.month && d.day == now.day) return hm;
  const wd = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  return '${wd[d.weekday - 1]} ${d.day} $hm';
}

// ---- maintenance windows (panel 7.9.50) ------------------------------------------------------------

class _MaintSpec {
  final String title;
  final int minutes;
  final List<String> ids; // none: all monitors
  final String who;
  const _MaintSpec(this.title, this.minutes, this.ids, this.who);
}

/// Asks for a name, how long and which monitors, then starts a window now. Returns it, or null.
Future<UptimeWindow?> startMaintenance(BuildContext context, {required PanelClient client, required Guard guard, required String serverName,
    required List<Monitor> monitors, String? only, required Future<void> Function() onRevoked, required void Function(String) onError}) async {
  final spec = await showModalBottomSheet<_MaintSpec>(context: context, isScrollControlled: true, showDragHandle: true,
      builder: (_) => _MaintSheet(monitors: monitors, only: only));
  if (spec == null || !context.mounted) return null;
  final dur = uptimeMaintDurations.firstWhere((d) => d.$1 == spec.minutes, orElse: () => (spec.minutes, '${spec.minutes} min')).$2;
  final ok = await confirmAction(context, guard, ConfirmSpec(
    title: 'Start maintenance?',
    action: 'Start',
    authReason: 'Start maintenance (${spec.title}) on $serverName',
    needs: (c) => c.uptimeManage,
    impacts: ['${spec.who}: not checked for $dur from now, and no alert if they go down.', 'It ends by itself. End now ends it sooner.'],
  ));
  if (!ok) return null;
  try {
    return await client.uptimeMaintStart(spec.title, spec.minutes, spec.ids, newIdempotencyKey());
  } on ApiError catch (e) {
    if (e.unauthorised) { await onRevoked(); return null; }
    onError(e.message);
  } catch (_) {
    onError('Could not reach the server.');
  }
  return null;
}

/// Ends a window now (a weekly one only this time). Returns it, or null.
Future<UptimeWindow?> endMaintenance(BuildContext context, {required PanelClient client, required Guard guard, required String serverName,
    required String id, required String title, required Future<void> Function() onRevoked, required void Function(String) onError}) async {
  final ok = await confirmAction(context, guard, ConfirmSpec(
    title: 'End $title now?',
    action: 'End now',
    authReason: 'End maintenance ($title) on $serverName',
    needs: (c) => c.uptimeManage,
    impacts: const ['Its monitors are checked again at once, and alert again if they are down.'],
  ));
  if (!ok) return null;
  try {
    return await client.uptimeMaintEnd(id, newIdempotencyKey());
  } on ApiError catch (e) {
    if (e.unauthorised) { await onRevoked(); return null; }
    onError(e.message);
  } catch (_) {
    onError('Could not reach the server.');
  }
  return null;
}

class _MaintSheet extends StatefulWidget {
  final List<Monitor> monitors;
  final String? only;
  const _MaintSheet({required this.monitors, this.only});
  @override
  State<_MaintSheet> createState() => _MaintSheetState();
}

class _MaintSheetState extends State<_MaintSheet> {
  final name = TextEditingController(text: 'Maintenance');
  int minutes = 60;
  late bool all = widget.only == null;
  late final Set<String> chosen = {if (widget.only != null) widget.only!};

  @override
  void dispose() { name.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final ok = name.text.trim().isNotEmpty && (all || chosen.isNotEmpty);
    return SafeArea(child: Padding(
      padding: EdgeInsets.fromLTRB(18, 0, 18, 18 + MediaQuery.of(context).viewInsets.bottom),
      child: ConstrainedBox(constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.85), child: SingleChildScrollView(child: Column(
        crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text('Start maintenance', style: TextStyle(color: c.ink, fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text('From now. Its monitors are not checked and raise no alert, and the time does not count against their uptime. '
              'Planned and weekly windows are made on the web panel.', style: TextStyle(color: c.muted, fontSize: 13)),
          const SizedBox(height: 14),
          TextField(controller: name, maxLength: 60, onTapOutside: (_) => hideKeyboard(), textInputAction: TextInputAction.done,
              decoration: const InputDecoration(labelText: 'Name', counterText: ''), onChanged: (_) => setState(() {})),
          const SizedBox(height: 12),
          Text('For', style: TextStyle(color: c.ink, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (m, w) in uptimeMaintDurations) ChoiceChip(label: Text(w), selected: minutes == m, onSelected: (_) => setState(() => minutes = m)),
          ]),
          const SizedBox(height: 8),
          SwitchListTile(contentPadding: EdgeInsets.zero, value: all, onChanged: (v) => setState(() => all = v),
              title: const Text('All monitors'), subtitle: const Text('Those added later too')),
          if (!all)
            for (final m in widget.monitors)
              CheckboxListTile(contentPadding: EdgeInsets.zero, value: chosen.contains(m.id), title: Text(m.name), subtitle: Text(m.kindWord),
                  onChanged: (v) => setState(() => v == true ? chosen.add(m.id) : chosen.remove(m.id))),
          const SizedBox(height: 12),
          SizedBox(width: double.infinity, child: FilledButton(
            onPressed: !ok ? null : () {
              final ids = all ? <String>[] : [for (final m in widget.monitors) if (chosen.contains(m.id)) m.id];
              final who = all ? 'All monitors' : ids.length == 1 ? widget.monitors.firstWhere((m) => m.id == ids.first).name : '${ids.length} monitors';
              Navigator.pop(context, _MaintSpec(name.text.trim(), minutes, ids, who));
            },
            child: const Text('Next'),
          )),
        ],
      ))),
    ));
  }
}

class _MaintCard extends StatelessWidget {
  final UptimeWindow w;
  final VoidCallback? onEnd;
  const _MaintCard({required this.w, this.onEnd});
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final when = w.active && w.until != null ? 'On now, until ${_clock(w.until!)}' : w.next != null ? 'Next: ${_clock(w.next!.$1)} to ${_clock(w.next!.$2)}' : '';
    return Card(child: Padding(padding: const EdgeInsets.fromLTRB(12, 10, 8, 10), child: Row(children: [
      Icon(w.active ? Icons.build_circle_rounded : w.kind == 'weekly' ? Icons.event_repeat_rounded : Icons.event_rounded, color: w.active ? maintBlue : c.muted),
      const SizedBox(width: 10),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(w.title, style: TextStyle(color: c.ink, fontWeight: FontWeight.w700)),
        Text([when, if (w.every.isNotEmpty) w.every, w.forWhom].where((x) => x.isNotEmpty).join(' · '), style: TextStyle(color: c.muted, fontSize: 12.5)),
      ])),
      if (onEnd != null) TextButton(onPressed: onEnd, child: const Text('End now')),
    ])));
  }
}

String _ago(int? t) {
  if (t == null) return '';
  final s = math.max(0, DateTime.now().millisecondsSinceEpoch ~/ 1000 - t);
  return s < 90 ? '$s s ago' : s < 5400 ? '${(s / 60).round()} min ago' : s < 129600 ? '${(s / 3600).round()} h ago' : '${(s / 86400).round()} days ago';
}

String _when(int t) {
  final d = DateTime.fromMillisecondsSinceEpoch(t * 1000);
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
}

class UptimePage extends StatefulWidget {
  final PanelClient client;
  final String serverName;
  final bool canManage;
  final Guard guard;
  final Future<void> Function() onRevoked;
  final String? openId; // a notification about this monitor
  final bool hasJournal; // panel 7.9.46: a monitor's screen opens the logs around its last failure
  final bool hasMaint; // panel 7.9.50: maintenance windows
  const UptimePage({super.key, required this.client, required this.serverName, required this.canManage, required this.guard, required this.onRevoked, this.openId, this.hasJournal = false, this.hasMaint = false});
  @override
  State<UptimePage> createState() => _UptimePageState();
}

class _UptimePageState extends State<UptimePage> {
  UptimeList? d;
  UptimeWindows? ml;
  String? error, done;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _load().then((_) {
      final id = widget.openId;
      if (id != null && mounted && d != null && d!.monitors.any((m) => m.id == id)) _open(d!.monitors.firstWhere((m) => m.id == id));
    });
  }

  Future<void> _load() async {
    try {
      final x = await widget.client.uptime();
      UptimeWindows? w;
      if (widget.hasMaint) {
        try { w = await widget.client.uptimeMaintenance(); } on ApiError catch (e) { if (e.unauthorised) rethrow; } catch (_) {}
      }
      if (mounted) setState(() { d = x; ml = w ?? ml; error = null; loading = false; });
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (mounted) setState(() { error = e.message; loading = false; });
    } catch (_) {
      if (mounted) setState(() { error = 'Could not reach the server.'; loading = false; });
    }
  }

  Future<void> _open(Monitor m) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => MonitorPage(client: widget.client, serverName: widget.serverName, monitor: m,
        canManage: widget.canManage, guard: widget.guard, onRevoked: widget.onRevoked, hasJournal: widget.hasJournal, hasMaint: widget.hasMaint)));
    if (mounted) await _load();
  }

  void _fail(String m) { if (mounted) setState(() { error = m; done = null; }); }

  Future<void> _start() async {
    final x = d;
    if (x == null) return;
    final w = await startMaintenance(context, client: widget.client, guard: widget.guard, serverName: widget.serverName, monitors: x.monitors,
        onRevoked: widget.onRevoked, onError: _fail);
    if (w == null || !mounted) return;
    setState(() { done = '${w.title}: on now${w.until != null ? ', until ${_clock(w.until!)}' : ''}.'; error = null; });
    await _load();
  }

  Future<void> _end(UptimeWindow w) async {
    final x = await endMaintenance(context, client: widget.client, guard: widget.guard, serverName: widget.serverName, id: w.id, title: w.title,
        onRevoked: widget.onRevoked, onError: _fail);
    if (x == null || !mounted) return;
    setState(() { done = '${w.title}: ended. Its monitors are checked again now.'; error = null; });
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final x = d;
    return Scaffold(
      appBar: plainBar(),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 28), children: [
          PageHeading('Uptime', subtitle: widget.serverName),
          const ScreenTip('uptime'),   // 0.72.0
          if (error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(error!)),
          if (done != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(done!, color: c.ok)),
          if (loading && x == null) const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
          if (x != null) ...[
            Row(children: [
              for (final (w, t, n) in [('Up', 'ok', x.count['up'] ?? 0), ('Down', 'bad', x.count['down'] ?? 0),
                  ('Failing', 'warn', x.count['pending'] ?? 0), ('Paused', 'muted', x.pausedOnly),
                  if (x.inMaintenance > 0) ('Maint.', 'info', x.inMaintenance)])
                Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 3), child: Panel(padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
                    child: Column(children: [
                      Text('$n', style: TextStyle(color: n > 0 ? _tone(context, t) : c.muted, fontSize: 22, fontWeight: FontWeight.w800)),
                      Text(w, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.muted, fontSize: 12)),
                    ])))),
            ]),
            const SizedBox(height: 10),
            if (widget.hasMaint && ((ml?.current.isNotEmpty ?? false) || (widget.canManage && x.monitors.isNotEmpty))) ...[
              Row(children: [
                Expanded(child: Text('Maintenance', style: TextStyle(color: c.ink, fontWeight: FontWeight.w700, fontSize: 15))),
                if (widget.canManage && x.monitors.isNotEmpty)
                  TextButton.icon(onPressed: _start, icon: const Icon(Icons.build_circle_outlined), label: const Text('Start maintenance')),
              ]),
              for (final w in ml?.current ?? const <UptimeWindow>[])
                Padding(padding: const EdgeInsets.only(bottom: 6), child: _MaintCard(w: w, onEnd: widget.canManage && w.active ? () => _end(w) : null)),
              const SizedBox(height: 6),
            ],
            if (x.monitors.isEmpty)
              Panel(child: Text('No monitors yet. An administrator adds them on the web panel\'s Uptime page: a website, a port, a host to ping, a container or a service.',
                  style: TextStyle(color: c.muted, fontSize: 13.5))),
            for (final m in x.ordered) Padding(padding: const EdgeInsets.only(bottom: 8), child: _MonitorCard(m: m, onTap: () => _open(m))),
            Padding(padding: const EdgeInsets.only(top: 4), child: Text(
                'Checks run from the server. Each check is kept ${x.keepDays} days. Add, edit and remove monitors on the web panel.',
                style: TextStyle(color: c.muted, fontSize: 12))),
          ],
        ]),
      ),
    );
  }
}

class _MonitorCard extends StatelessWidget {
  final Monitor m;
  final VoidCallback onTap;
  const _MonitorCard({required this.m, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Card(child: InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(m.name, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.ink, fontWeight: FontWeight.w700, fontSize: 15))),
          if (m.up24 != null) Padding(padding: const EdgeInsets.only(left: 6), child: Pill(pctWords(m.up24), _tone(context, m.uptimeTone))),
          Padding(padding: const EdgeInsets.only(left: 6), child: Pill(m.statusWord, _tone(context, m.tone))),
        ]),
        const SizedBox(height: 3),
        Text('${m.kindWord} · ${m.target}${m.status == 'up' && m.ms != null ? ' · ${msWords(m.ms)}' : ''}',
            maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.muted, fontSize: 12.5)),
        const SizedBox(height: 8),
        BeatsBar(beats: m.beats),
      ])),
    ));
  }
}

/// The last heartbeats as small bars, newest on the right; a short history starts on the right, as on the web.
class BeatsBar extends StatelessWidget {
  final List<Beat> beats;
  final int slots;
  const BeatsBar({super.key, required this.beats, this.slots = 40});
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final shown = beats.length > slots ? beats.sublist(beats.length - slots) : beats;
    return Semantics(
      label: shown.isEmpty ? 'No checks yet' : '${shown.where((b) => b.ok).length} of the last ${shown.length} checks were up',
      child: SizedBox(height: 18, child: Row(children: [
        for (var i = 0; i < slots - shown.length; i++) _bar(c.border),
        for (final b in shown) _bar(b.ok ? c.ok : c.bad),
      ])),
    );
  }

  Widget _bar(Color col) => Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 1),
      child: DecoratedBox(decoration: BoxDecoration(color: col, borderRadius: BorderRadius.circular(3)))));
}

class MonitorPage extends StatefulWidget {
  final PanelClient client;
  final String serverName;
  final Monitor monitor;
  final bool canManage;
  final Guard guard;
  final Future<void> Function() onRevoked;
  final bool hasJournal; // panel 7.9.46
  final bool hasMaint; // panel 7.9.50
  const MonitorPage({super.key, required this.client, required this.serverName, required this.monitor, required this.canManage, required this.guard, required this.onRevoked, this.hasJournal = false, this.hasMaint = false});
  @override
  State<MonitorPage> createState() => _MonitorPageState();
}

class _MonitorPageState extends State<MonitorPage> {
  /// The newest failed check (panel clock), or when a monitor that is down started failing.
  static int? _lastFailure(Monitor m) {
    for (final b in m.beats.reversed) {
      if (!b.ok) return b.t;
    }
    return m.status == 'down' ? m.since : null;
  }

  late Monitor m = widget.monitor;
  UptimeHistory? h;
  String range = '24h';
  String? error, done, busy;
  int seq = 0;
  final Map<String, String> _keys = {};

  @override
  void initState() {
    super.initState();
    _history();
  }

  @override
  void dispose() { seq++; super.dispose(); }

  Future<void> _reload() async {
    try {
      final x = await widget.client.uptimeOne(m.id);
      if (mounted) setState(() => m = x);
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) setState(() => error = 'Could not reach the server.');
    }
    await _history();
  }

  Future<void> _history() async {
    final my = ++seq;
    try {
      final x = await widget.client.uptimeHistory(m.id, range);
      if (mounted && my == seq) setState(() => h = x);
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (mounted && my == seq) setState(() => error = e.message);
    } catch (_) {
      if (mounted && my == seq) setState(() => error = 'Could not load the history.');
    }
  }

  Future<void> _act(String what) async {
    final pause = what == 'pause', resume = what == 'resume';
    final ok = await confirmAction(context, widget.guard, ConfirmSpec(
      title: pause ? 'Pause ${m.name}?' : resume ? 'Resume ${m.name}?' : 'Check ${m.name} now?',
      action: pause ? 'Pause' : resume ? 'Resume' : 'Check',
      authReason: '${pause ? 'Pause' : resume ? 'Resume' : 'Check'} the monitor ${m.name} on ${widget.serverName}',
      needs: (c) => c.uptimeManage,
      impacts: pause
          ? const ['It is not checked until it is resumed, and it raises no alert, even if what it watches goes down.']
          : resume
              ? const ['It is checked again, every so often as set on the web.']
              : ['The server checks ${m.target} once, now, and records it like any other check.'],
    ));
    if (!ok || !mounted) return;
    setState(() { busy = what; done = null; error = null; });
    final key = _keys[what] ??= newIdempotencyKey();
    try {
      final x = what == 'check' ? await widget.client.uptimeCheck(m.id, key) : await widget.client.uptimePause(m.id, pause, key);
      _keys.remove(what);
      if (!mounted) return;
      setState(() {
        m = x;
        done = what == 'check' ? '${x.statusWord}. ${x.msg}' : pause ? 'Paused.' : 'Resumed. It is checked within a few seconds.';
      });
      await _history();
    } on ApiError catch (e) {
      if (e.status != 0) _keys.remove(what);
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) setState(() => error = 'Could not reach the server.');
    } finally {
      if (mounted) setState(() => busy = null);
    }
  }

  void _fail(String msg) { if (mounted) setState(() { error = msg; done = null; }); }

  Future<void> _maint() async {
    setState(() { busy = 'maint'; done = null; error = null; });
    try {
      final mi = m.maintenance;
      if (mi != null) {
        final w = await endMaintenance(context, client: widget.client, guard: widget.guard, serverName: widget.serverName, id: mi.id, title: mi.title,
            onRevoked: widget.onRevoked, onError: _fail);
        if (w != null && mounted) setState(() => done = '${mi.title}: ended. It is checked again now.');
      } else {
        final w = await startMaintenance(context, client: widget.client, guard: widget.guard, serverName: widget.serverName, monitors: [m], only: m.id,
            onRevoked: widget.onRevoked, onError: _fail);
        if (w != null && mounted) setState(() => done = '${w.title}: on now${w.until != null ? ', until ${_clock(w.until!)}' : ''}.');
      }
    } finally {
      if (mounted) setState(() => busy = null);
    }
    if (mounted) await _reload();
  }

  Widget _spin(String what, IconData icon) =>
      busy == what ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : Icon(icon);

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final x = h;
    final mi = m.maintenance;
    final line = mi != null
        ? 'In maintenance (${mi.title}) until ${_clock(mi.until)}: not checked, and no alert.'
        : m.status == 'paused'
        ? 'Paused: not checked until it is resumed.'
        : m.last == null
            ? 'Not checked yet.'
            : [if (m.msg.isNotEmpty) m.msg, 'checked ${_ago(m.last)}', if (m.since != null) '${m.status == 'up' ? 'up' : 'failing'} since ${_when(m.since!)}'].join(' · ');
    return Scaffold(
      appBar: plainBar(),
      body: RefreshIndicator(
        onRefresh: _reload,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 28), children: [
          PageHeading(m.name, subtitle: '${m.kindWord} · ${m.target}${m.interval != null ? ' · every ${m.interval} s' : ''}'),
          if (error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(error!)),
          if (done != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(done!, color: c.ok)),
          Panel(child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            IconBadge(m.inMaintenance ? Icons.build_circle_rounded : m.status == 'up' ? Icons.check_circle_rounded : m.status == 'paused' ? Icons.pause_circle_rounded : m.status == 'waiting' ? Icons.hourglass_empty_rounded : Icons.error_rounded,
                _tone(context, m.tone), size: 46),
            const SizedBox(width: 14),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Pill(m.statusWord, _tone(context, m.tone)),
              const SizedBox(height: 6),
              Text(line, style: TextStyle(color: m.status == 'down' ? c.bad : m.status == 'pending' ? c.warn : c.ink, fontSize: 14)),
            ])),
          ])),
          const SizedBox(height: 10),
          GridView.count(
            crossAxisCount: 2, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), mainAxisSpacing: 8, crossAxisSpacing: 8, childAspectRatio: 2.6,
            children: [
              for (final (k, v) in <(String, String)>[
                if (m.hasTimes) ('Response', m.status == 'up' ? msWords(m.ms) : '–'),
                if (m.hasTimes) ('Average, 24 h', msWords(m.avg24)),
                ('Uptime, 24 h', pctWords(m.up24)),
                ('Uptime, 7 days', pctWords(m.up7d)),
                ('Uptime, 30 days', pctWords(m.up30d)),
                if (m.certWords.isNotEmpty) ('Certificate', m.certWords),
              ])
                Panel(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text(v, style: TextStyle(color: c.ink, fontSize: 17, fontWeight: FontWeight.w700)),
                  Text(k, style: TextStyle(color: c.muted, fontSize: 12)),
                ])),
            ],
          ),
          const SectionTitle('Last checks'),
          Panel(padding: const EdgeInsets.all(12), child: BeatsBar(beats: m.beats, slots: 60)),
          if (widget.hasJournal && _lastFailure(m) != null)
            Padding(padding: const EdgeInsets.only(top: 8), child: OutlinedButton.icon(
              icon: const Icon(Icons.receipt_long_outlined),
              label: Text('Logs around the last failure (${_when(_lastFailure(m)!)})'),
              onPressed: () {
                final t = _lastFailure(m)!;
                Navigator.push(context, MaterialPageRoute(builder: (_) => JournalPage(client: widget.client, serverName: widget.serverName,
                    onRevoked: widget.onRevoked, window: [t - 300, t + 300], title: 'Logs: ${m.name}')));
              },
            )),
          SectionTitle(m.hasTimes ? 'Response time' : 'History'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final r in uptimeRanges) ChoiceChip(label: Text(uptimeRangeWords[r]!), selected: range == r, onSelected: (_) {
              if (r == range) return;
              setState(() { range = r; h = null; });
              _history();
            }),
          ]),
          const SizedBox(height: 8),
          if (x == null) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
          if (x != null && x.points.isEmpty) Panel(child: Text('No checks in the last ${uptimeRangeWords[range]}.', style: TextStyle(color: c.muted, fontSize: 13))),
          if (x != null && x.points.isNotEmpty) ...[
            if (m.hasTimes) Panel(padding: const EdgeInsets.all(12), child: SizedBox(height: 160, width: double.infinity, child: CustomPaint(painter: UptimePainter(
                history: x, now: DateTime.now().millisecondsSinceEpoch ~/ 1000, line: c.brand, down: c.bad, grid: c.border, text: c.muted)))),
            Padding(padding: const EdgeInsets.only(top: 6), child: Text(
                '${x.checks} check${x.checks == 1 ? '' : 's'}${x.failedBuckets > 0 ? '; red marks a stretch with a failed check (${x.failedBuckets} of ${x.points.length})' : ', all up'}.',
                style: TextStyle(color: c.muted, fontSize: 12))),
          ],
          if (widget.canManage) ...[
            const SizedBox(height: 16),
            Row(children: [
              Expanded(child: FilledButton.icon(onPressed: busy != null ? null : () => _act('check'), icon: _spin('check', Icons.refresh_rounded), label: const Text('Check now'))),
              const SizedBox(width: 10),
              Expanded(child: OutlinedButton.icon(onPressed: busy != null ? null : () => _act(m.paused ? 'resume' : 'pause'),
                  icon: _spin(m.paused ? 'resume' : 'pause', m.paused ? Icons.play_arrow_rounded : Icons.pause_rounded), label: Text(m.paused ? 'Resume' : 'Pause'))),
            ]),
            if (widget.hasMaint && !m.paused)
              Padding(padding: const EdgeInsets.only(top: 10), child: SizedBox(width: double.infinity, child: OutlinedButton.icon(
                onPressed: busy != null ? null : _maint,
                icon: _spin('maint', m.inMaintenance ? Icons.stop_circle_outlined : Icons.build_circle_outlined),
                label: Text(m.inMaintenance ? 'End maintenance now' : 'Start maintenance'),
              ))),
          ],
        ]),
      ),
    );
  }
}

/// Response time over the range, broken where nothing up was recorded, with failed stretches shaded red.
class UptimePainter extends CustomPainter {
  static const leftPad = 48.0;
  final UptimeHistory history;
  final int now;
  final Color line, down, grid, text;
  UptimePainter({required this.history, required this.now, required this.line, required this.down, required this.grid, required this.text});

  static const spans = {'1h': 3600, '24h': 86400, '7d': 604800, '30d': 2592000};

  @override
  void paint(Canvas canvas, Size size) {
    const top = 6.0, bottom = 16.0;
    final span = spans[history.range] ?? 86400, t0 = now - span;
    final w = math.max(1.0, size.width - leftPad), h = math.max(1.0, size.height - top - bottom);
    final mx = history.maxMs ?? 10.0;
    final raw = math.max(10.0, mx * 1.15), q = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble(), r = raw / q;
    final yMax = (r <= 2 ? 2 : r <= 5 ? 5 : 10) * q;
    double x(int t) => leftPad + ((t - t0) / span).clamp(0.0, 1.0) * w;
    double y(double v) => top + (1 - (v / yMax).clamp(0.0, 1.0)) * h;
    final gp = Paint()..color = grid..strokeWidth = 1;
    for (final f in const [0.0, 0.5, 1.0]) {
      final yy = top + f * h;
      canvas.drawLine(Offset(leftPad, yy), Offset(size.width, yy), gp);
      final tp = TextPainter(text: TextSpan(text: msWords(yMax * (1 - f)), style: TextStyle(color: text, fontSize: 10)), textDirection: TextDirection.ltr)
        ..layout(maxWidth: leftPad - 4);
      tp.paint(canvas, Offset(0, (yy - tp.height / 2).clamp(0.0, size.height - tp.height)));
    }
    for (final (f, align) in const [(0.0, 0), (1.0, 2)]) {
      final t = t0 + (span * f).round();
      final d = DateTime.fromMillisecondsSinceEpoch(t * 1000);
      String two(int n) => n.toString().padLeft(2, '0');
      final s = span > 86400 ? '${d.day}/${d.month}' : '${two(d.hour)}:${two(d.minute)}';
      final tp = TextPainter(text: TextSpan(text: s, style: TextStyle(color: text, fontSize: 10)), textDirection: TextDirection.ltr)..layout();
      tp.paint(canvas, Offset(align == 0 ? leftPad : size.width - tp.width, size.height - tp.height));
    }
    final dp = Paint()..color = down.withAlpha(80);
    for (final p in history.points) {
      if (p.ok < 1) canvas.drawRect(Rect.fromLTWH(x(p.t), top, math.max(2.0, x(p.t + history.step) - x(p.t)), h), dp);
    }
    final stroke = Paint()..color = line..strokeWidth = 1.8..style = PaintingStyle.stroke..strokeJoin = StrokeJoin.round;
    for (final seg in history.segments) {
      final mid = history.step ~/ 2;
      if (seg.length == 1) {
        canvas.drawCircle(Offset(x(seg.first.t + mid), y(seg.first.ms!)), 2.4, Paint()..color = line);
        continue;
      }
      final path = Path()..moveTo(x(seg.first.t + mid), y(seg.first.ms!));
      for (final p in seg.skip(1)) { path.lineTo(x(p.t + mid), y(p.ms!)); }
      final area = Path.from(path)..lineTo(x(seg.last.t + mid), top + h)..lineTo(x(seg.first.t + mid), top + h)..close();
      canvas.drawPath(area, Paint()..color = line.withAlpha(36));
      canvas.drawPath(path, stroke);
    }
  }

  @override
  bool shouldRepaint(covariant UptimePainter o) => o.history != history || o.now != now || o.line != line;
}
