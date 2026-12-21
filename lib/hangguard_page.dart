import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'backups.dart' show newIdempotencyKey;
import 'confirm.dart';
import 'hangguard.dart';
import 'journal_page.dart';
import 'safety.dart';
import 'ui.dart';
import 'tips.dart';

/// The Hang guard (panel 7.9.57, the web's Hang guard page; app 0.70.0). How the last boot ended (after one that stopped
/// without shutting down: when, what the log shows, and the logs of its last minutes), and the three protections that keep
/// a server from freezing or make it restart by itself. Anyone who may view reads it; an administrator on a full phone
/// turns the protections on and off.
/// A time on the phone's clock: "14:05" today, "Fri 18 14:05" otherwise.
String _when(int t) {
  final d = DateTime.fromMillisecondsSinceEpoch(t * 1000), now = DateTime.now();
  String two(int n) => n.toString().padLeft(2, '0');
  final hm = '${two(d.hour)}:${two(d.minute)}';
  if (d.year == now.year && d.month == now.month && d.day == now.day) return hm;
  const wd = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  return '${wd[d.weekday - 1]} ${d.day} $hm';
}

class HangGuardPage extends StatefulWidget {
  final PanelClient client;
  final String serverName;
  final bool canManage;
  final bool canLogs; // the journal (panel 7.9.46): open the logs of the boot's last minutes
  final Guard guard;
  final Future<void> Function() onRevoked;
  const HangGuardPage({super.key, required this.client, required this.serverName, required this.canManage, this.canLogs = false,
      required this.guard, required this.onRevoked});
  @override
  State<HangGuardPage> createState() => _HangGuardPageState();
}

class _HangGuardPageState extends State<HangGuardPage> {
  HangGuard? h;
  String? error, done;
  String? busy; // the item being switched, or 'all'
  bool loading = true;
  final Map<String, String> _keys = {}; // what -> Idempotency-Key, kept for a retry of the same press

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final x = await widget.client.hangGuard();
      if (mounted) setState(() { h = x; error = null; });
    } catch (e) {
      if (e is ApiError && e.unauthorised) {
        await widget.onRevoked();
        return;
      }
      if (mounted) setState(() => error = e is ApiError ? e.message : 'Could not load the Hang guard.');
    }
    if (mounted) setState(() => loading = false);
  }

  static const _impactsOn = {
    'earlyoom': ['When memory and swap are almost full, earlyoom ends the program using the most memory.',
        'Never SSH, systemd, nginx, the panel, the VPN or Docker itself.'],
    'restart': ['After a kernel crash, or a processor stuck in the kernel, the server restarts by itself after 10 seconds.',
        'Kept after a restart. The same settings are on the Kernel settings page.'],
    'journal': ['The journal is kept on disk, at most 300 MB, so the log of a boot that froze can be read afterwards.'],
  };
  static const _impactsOff = {
    'earlyoom': ['When memory runs out, the whole server may slow to a stop until someone restarts it.'],
    'restart': ['After a kernel crash the server stays stopped until someone restarts it.'],
    'journal': ['The log is kept in memory only, and is lost at every restart.'],
  };

  Future<void> _set(Protection p, bool on) async {
    final ok = await confirmAction(context, widget.guard, ConfirmSpec(
      title: on ? 'Turn on: ${p.title}?' : 'Turn off: ${p.title}?',
      action: on ? 'Turn on' : 'Turn off',
      destructive: !on,
      authReason: '${on ? 'Turn on' : 'Turn off'} ${p.title.toLowerCase()} on ${widget.serverName}',
      needs: (c) => c.hangguardManage,
      impacts: (on ? _impactsOn : _impactsOff)[p.id] ?? const [],
    ));
    if (!ok || !mounted) return;
    await _run(p.id, () => widget.client.hangGuardSet(p.id, on, _keys['${p.id} $on'] ??= newIdempotencyKey()), '${p.id} $on',
        on ? '${p.title}: on.' : '${p.title}: off.');
  }

  Future<void> _all(HangGuard x) async {
    final names = [for (final id in x.todo) x.item(id)?.title ?? id];
    final ok = await confirmAction(context, widget.guard, ConfirmSpec(
      title: 'Turn on everything recommended?',
      action: 'Turn on',
      authReason: 'Turn on the Hang guard on ${widget.serverName}',
      needs: (c) => c.hangguardManage,
      impacts: [for (final n in names) '$n.', 'Each can be turned off again here or on the web panel.'],
    ));
    if (!ok || !mounted) return;
    await _run('all', () => widget.client.hangGuardSet(null, true, _keys['all'] ??= newIdempotencyKey()), 'all', 'Everything recommended is on.');
  }

  Future<void> _run(String what, Future<HangGuard> Function() call, String keyName, String words) async {
    setState(() { busy = what; done = null; error = null; });
    try {
      final r = await call();
      _keys.remove(keyName);
      if (mounted) setState(() { h = r; done = words; });
    } on ApiError catch (e) {
      if (e.status != 0) _keys.remove(keyName); // the server answered: a new press is a new action
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) setState(() => error = 'Could not reach the server.');
    } finally {
      if (mounted) setState(() => busy = null);
    }
  }

  void _openLogs(LastBoot b) {
    final w = b.logWindow;
    if (w == null) return;
    Navigator.push(context, MaterialPageRoute(builder: (_) => JournalPage(client: widget.client, serverName: widget.serverName,
        onRevoked: widget.onRevoked, window: w, title: 'Before it stopped')));
  }

  Color _tone(BuildContext context, String t) {
    final c = context.c;
    return switch (t) { 'ok' => c.ok, 'bad' => c.bad, 'warn' => c.warn, _ => c.muted };
  }

  Widget _lastBoot(BuildContext context, HangGuard x) {
    final c = context.c, b = x.lastBoot;
    if (!b.stopped) {
      return Panel(child: Row(children: [
        Icon(b.known ? Icons.check_circle_rounded : Icons.help_outline_rounded, size: 18, color: b.known ? c.ok : c.muted),
        const SizedBox(width: 10),
        Expanded(child: Text(
            b.known ? 'The last boot ended by shutting down normally${b.end != null ? ' (${_when(b.end!)})' : ''}.' : 'The log holds no earlier boot to look at.',
            style: TextStyle(color: c.ink, fontSize: 13.5))),
      ]));
    }
    return Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(b.title, style: TextStyle(color: c.bad, fontSize: 15.5, fontWeight: FontWeight.w700)),
      const SizedBox(height: 4),
      if (b.end != null) Text('Its last boot ended at about ${_when(b.end!)}.', style: TextStyle(color: c.ink, fontSize: 13.5)),
      const SizedBox(height: 4),
      Text(b.detail, style: TextStyle(color: c.ink, fontSize: 13.5)),
      if (b.kinds.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Wrap(spacing: 6, runSpacing: 6, children: [
        for (final k in b.kinds) Pill(hangKinds[k]!, c.bad),
      ])),
      if (b.signs.isNotEmpty) ...[
        const SizedBox(height: 10),
        Text('From the log', style: TextStyle(color: c.muted, fontSize: 12.5, fontWeight: FontWeight.w600)),
        for (final s in b.signs.reversed)
          Padding(padding: const EdgeInsets.only(top: 6), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${_when(s.t)} · ${s.kindWord}${s.source.isNotEmpty ? ' · ${s.source}' : ''}', style: TextStyle(color: c.muted, fontSize: 11.5)),
            Text(s.message, style: TextStyle(color: c.ink, fontSize: 12.5, fontFamily: 'monospace'), maxLines: 4, overflow: TextOverflow.ellipsis),
          ])),
      ],
      if (widget.canLogs && b.logWindow != null) Padding(padding: const EdgeInsets.only(top: 10), child: OutlinedButton.icon(
        onPressed: () => _openLogs(b),
        icon: const Icon(Icons.receipt_long_outlined),
        label: const Text('Logs of its last minutes'),
      )),
    ]));
  }

  Widget _protection(BuildContext context, HangGuard x, Protection p) {
    final c = context.c;
    final word = !p.available ? 'Not installed' : p.on ? 'On' : 'Off';
    final tone = !p.available ? c.muted : p.on ? c.ok : c.warn;
    final can = widget.canManage && p.available;
    return Padding(padding: const EdgeInsets.only(top: 10), child: Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text(p.title, style: TextStyle(color: c.ink, fontSize: 14.5, fontWeight: FontWeight.w700))),
        if (busy == p.id) const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
        else if (can) Switch(value: p.on, onChanged: busy != null ? null : (v) => _set(p, v))
        else Pill(word, tone),
      ]),
      const SizedBox(height: 4),
      Text(p.detail, style: TextStyle(color: c.muted, fontSize: 12.5)),
      if (p.id == 'earlyoom' && x.small && x.memoryMb != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(
          'This server has ${x.memoryMb} MB of memory: on a small server like this, it is the most useful protection here.',
          style: TextStyle(color: c.ink, fontSize: 12.5))),
      if (p.note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(p.note, style: TextStyle(color: p.available ? c.muted : c.warn, fontSize: 12))),
    ])));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final x = h;
    return Scaffold(
      appBar: plainBar(),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 28), children: [
          PageHeading('Hang guard', subtitle: widget.serverName),
          const ScreenTip('hangguard'),   // 0.72.0
          if (error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(error!)),
          if (done != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(done!, color: c.ok)),
          if (loading && x == null) const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
          if (x != null) ...[
            Panel(child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              IconBadge(x.lastBoot.stopped ? Icons.report_rounded : Icons.health_and_safety_rounded, _tone(context, x.tone), size: 48),
              const SizedBox(width: 14),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(x.headline, style: TextStyle(color: c.ink, fontSize: 16.5, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text('A server that runs out of memory, or whose kernel gets stuck, can stop answering until someone restarts it. '
                    'These keep that from happening, or make it restart by itself.', style: TextStyle(color: c.muted, fontSize: 12.5)),
              ])),
            ])),
            const SectionTitle('Last boot'),
            _lastBoot(context, x),
            const SectionTitle('Protections'),
            if (widget.canManage && x.todo.isNotEmpty) FilledButton.icon(
              onPressed: busy != null ? null : () => _all(x),
              icon: busy == 'all' ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.shield_rounded),
              label: const Text('Turn on everything recommended'),
            ),
            for (final p in x.protections) _protection(context, x, p),
            const SectionTitle('Also'),
            Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final f in <(String, String)>[
                if (x.memoryMb != null) ('Memory', '${x.memoryMb} MB'),
                if (x.swapMb != null) ('Swap', x.swapMb! > 0 ? '${x.swapMb} MB' : 'None (add some on the web panel\'s Swap page)'),
                ('Watchdog', x.watchdogDevice ? (x.watchdogRuntime.isNotEmpty ? 'In use (${x.watchdogRuntime})' : 'Present, not in use') : 'None (most cloud servers have none)'),
              ])
                Padding(padding: const EdgeInsets.only(top: 3), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(width: 90, child: Text(f.$1, style: TextStyle(color: c.muted, fontSize: 13))),
                  Expanded(child: Text(f.$2, style: TextStyle(color: c.ink, fontSize: 13))),
                ])),
            ])),
            if (!widget.canManage) Padding(padding: const EdgeInsets.only(top: 14), child: Text(
                'An administrator on a full phone, or on the web panel, can turn these on and off.', style: TextStyle(color: c.muted, fontSize: 12.5))),
            Padding(padding: const EdgeInsets.only(top: 14), child: Text(
                'The same as System, Hang guard on the web panel.', style: TextStyle(color: c.muted, fontSize: 12.5))),
          ],
        ]),
      ),
    );
  }
}
