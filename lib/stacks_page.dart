import 'dart:async';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'api.dart';
import 'backups.dart' show newIdempotencyKey;
import 'cbackups_page.dart';
import 'confirm.dart';
import 'containers.dart';
import 'containers_page.dart';
import 'safety.dart';
import 'stacks.dart';
import 'ui.dart';

/// Stacks (panel 6.89.0; app 0.51.0): the Compose projects written in the web panel's Stacks editor, for administrators on a
/// full phone. Each stack's services and containers (a container opens its own screen), its Quick VPN addresses, its log
/// (followed live), and Deploy, Update and Take down, each followed as a job until it ends. Writing, editing and deleting a
/// stack stay on the web panel; its compose file never comes to the phone.
class StacksPage extends StatefulWidget {
  final PanelClient client;
  final String serverName;
  final bool canAct, canActContainers;
  final bool canBackups; // panel 6.95.0: administrators on a full phone
  final Guard guard;
  final Future<void> Function() onRevoked;
  const StacksPage({super.key, required this.client, required this.serverName, required this.canAct, required this.canActContainers,
      required this.guard, required this.onRevoked, this.canBackups = false});
  @override
  State<StacksPage> createState() => _StacksPageState();
}

class _StacksPageState extends State<StacksPage> {
  StackList? list;
  String? error;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final x = await widget.client.stacks();
      if (mounted) setState(() { list = x; error = null; });
    } catch (e) {
      if (e is ApiError && e.unauthorised) { await widget.onRevoked(); return; }
      if (mounted) setState(() => error = e is ApiError ? e.message : 'Could not load the stacks.');
    }
    if (mounted) setState(() => loading = false);
  }

  void _open(StackRow s) => Navigator.push(context, MaterialPageRoute(builder: (_) => StackPage(
      client: widget.client, serverName: widget.serverName, first: s, canAct: widget.canAct && (list?.compose ?? false),
      canActContainers: widget.canActContainers, canBackups: widget.canBackups, guard: widget.guard, onRevoked: widget.onRevoked))).then((_) => _load());

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final x = list;
    return Scaffold(
      appBar: plainBar(),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 28), children: [
          PageHeading('Stacks', subtitle: x == null ? widget.serverName : '${widget.serverName} - ${x.headline}'),
          if (error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(error!)),
          if (loading && x == null) const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
          if (x != null && x.installed && !x.compose) Padding(padding: const EdgeInsets.only(bottom: 12),
              child: Notice('Docker Compose is not installed on this server, so stacks cannot be deployed. Install it (docker-compose-v2) first.', color: c.warn)),
          if (x != null && x.stacks.isNotEmpty) Panel(padding: const EdgeInsets.symmetric(vertical: 4), child: Column(children: [
            for (var i = 0; i < x.stacks.length; i++) ...[
              if (i > 0) const Divider(height: 1, indent: 68),
              _row(context, x.stacks[i]),
            ],
          ])),
          if (x != null && x.installed && x.stacks.isEmpty) Notice('No stacks yet. Write one on the web panel: Services, Compose, New stack (or a template on the Containers page).', color: c.muted),
          if (x != null && !x.installed) Notice('${x.headline}.', color: c.muted),
          Padding(padding: const EdgeInsets.only(top: 14), child: Text(
              'Stacks are written, changed and deleted on the web panel. Their files can hold passwords, so they never come to the phone.',
              style: TextStyle(color: c.muted, fontSize: 12.5))),
        ]),
      ),
    );
  }

  Widget _row(BuildContext context, StackRow s) {
    final c = context.c;
    final sub = [
      s.services.map((v) => v.service).join(', '),
      if (s.autoUpdateHeld) 'Its last automatic update was rolled back' else if (s.autoUpdate) 'Updated automatically',
      for (final v in s.vpn) 'On the VPN: $v',
    ].where((t) => t.isNotEmpty).join('\n');
    return ListTile(
      leading: ContainerLogo(client: widget.client, name: s.icon, color: toneColor(context, s.tone)),
      title: Row(children: [
        Flexible(child: Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.ink, fontWeight: FontWeight.w700, fontSize: 15))),
        const SizedBox(width: 8),
        Flexible(child: Pill(s.word, toneColor(context, s.tone))),
        if (s.updates > 0) ...[const SizedBox(width: 6), Flexible(child: Pill(s.updates == 1 ? '1 update' : '${s.updates} updates', c.warn))],
      ]),
      subtitle: Text(sub, maxLines: 4, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.muted, fontSize: 12.5)),
      trailing: Icon(Icons.chevron_right_rounded, color: c.muted),
      onTap: () => _open(s),
    );
  }
}

/// One stack: what it is made of, its actions (each a job followed every 2 seconds), and its log.
class StackPage extends StatefulWidget {
  final PanelClient client;
  final String serverName;
  final StackRow first;
  final bool canAct, canActContainers;
  final bool canBackups; // panel 6.95.0
  final Guard guard;
  final Future<void> Function() onRevoked;
  const StackPage({super.key, required this.client, required this.serverName, required this.first, required this.canAct, required this.canActContainers,
      required this.guard, required this.onRevoked, this.canBackups = false});
  @override
  State<StackPage> createState() => _StackPageState();
}

class _StackPageState extends State<StackPage> {
  late StackRow s = widget.first;
  String? error, busy, logError;
  StackJob? job;
  List<StackLogLine> lines = [];
  int tail = 100, since = 0;
  bool follow = true, logLoading = true, times = false;
  Timer? _logTimer, _jobTimer;
  final Map<String, String> _keys = {}; // action -> Idempotency-Key, kept for a retry of the same press

  @override
  void initState() {
    super.initState();
    _loadLog(first: true);
  }

  @override
  void dispose() {
    _logTimer?.cancel();
    _jobTimer?.cancel();
    super.dispose();
  }

  Future<void> _reload() async {
    try {
      final x = await widget.client.stacks();
      final now = x.stacks.where((r) => r.name == s.name);
      if (mounted && now.isNotEmpty) setState(() => s = now.first);
    } catch (e) {
      if (e is ApiError && e.unauthorised) { await widget.onRevoked(); return; }
    }
  }

  Future<void> _loadLog({bool first = false}) async {
    _logTimer?.cancel();
    try {
      final x = await widget.client.stackLog(s.name, tail: tail, since: first ? 0 : since);
      if (!mounted) return;
      setState(() {
        lines = first ? x.lines : [...lines, ...newerStackLines(lines, x.lines)];
        if (lines.length > 3000) lines = lines.sublist(lines.length - 3000);
        since = nextSince(x.now);
        logError = null;
        logLoading = false;
      });
    } catch (e) {
      if (e is ApiError && e.unauthorised) { await widget.onRevoked(); return; }
      if (mounted) setState(() { logError = e is ApiError ? e.message : 'Could not load the log.'; logLoading = false; });
    }
    if (mounted && follow) _logTimer = Timer(const Duration(seconds: 3), _loadLog);
  }

  Future<void> _act(String action) async {
    final n = s.name;
    final ok = await confirmAction(context, widget.guard, ConfirmSpec(
      title: switch (action) { 'down' => 'Take $n down?', 'update' => 'Update $n?', _ => 'Deploy $n?' },
      action: switch (action) { 'down' => 'Take down', 'update' => 'Update', _ => 'Deploy' },
      authReason: '${switch (action) { 'down' => 'Take down', 'update' => 'Update', _ => 'Deploy' }} the stack $n on ${widget.serverName}',
      destructive: action == 'down',
      needs: (c) => c.stackActions,
      impacts: switch (action) {
        'down' => [
            'Its containers are stopped and removed, and its networks go: whatever $n serves is unavailable until it is deployed again.',
            'Its volumes and folders stay, so deploying it again brings it back with its data.',
            if (s.vpn.isNotEmpty) 'Its ports on the Quick VPN stop answering until it is deployed again.',
          ],
        'update' => [
            'The newest version of each of its images is downloaded (this can take minutes), then the containers whose image changed are made again.',
            'Those are unavailable for a moment while they are made again. Their data in volumes and folders stays.',
          ],
        _ => ['Docker Compose makes again whatever changed in its file since it last ran, and starts what is not running.', 'Nothing is downloaded unless an image is missing.'],
      },
    ));
    if (!ok || !mounted) return;
    setState(() { busy = action; error = null; job = null; });
    final key = _keys[action] ??= newIdempotencyKey();
    try {
      final r = await widget.client.stackAction(n, action, key);
      _keys.remove(action);
      _followJob(r.job);
    } on ApiError catch (e) {
      if (e.status != 0) _keys.remove(action); // the server answered: a new press is a new action
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (mounted) setState(() { error = e.message; busy = null; });
    } catch (_) {
      if (mounted) setState(() { error = 'Could not reach the server.'; busy = null; });
    }
  }

  Future<void> _followJob(String id) async {
    _jobTimer?.cancel();
    try {
      final j = await widget.client.stackJob(id);
      if (!mounted) return;
      setState(() => job = j);
      if (j.running) {
        _jobTimer = Timer(const Duration(seconds: 2), () => _followJob(id));
        return;
      }
      setState(() => busy = null);
      await _reload();
      if (follow) _loadLog();
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (mounted) setState(() { error = e.message; busy = null; });
    } catch (_) {
      if (mounted) _jobTimer = Timer(const Duration(seconds: 4), () => _followJob(id)); // the job goes on on the server; ask again
    }
  }

  Widget _button(String action, IconData icon, String label, {bool filled = false, bool red = false}) {
    final c = context.c;
    final spin = busy == action ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : Icon(icon);
    final on = busy != null ? null : () => _act(action);
    return filled
        ? FilledButton.icon(onPressed: on, icon: spin, label: Text(label))
        : OutlinedButton.icon(onPressed: on, icon: spin, label: Text(label), style: red ? OutlinedButton.styleFrom(foregroundColor: c.bad) : null);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final j = job;
    return Scaffold(
      appBar: plainBar(),
      body: RefreshIndicator(
        onRefresh: () async { await _reload(); await _loadLog(first: true); },
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 28), children: [
          Panel(child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ContainerLogo(client: widget.client, name: s.icon, color: toneColor(context, s.tone), size: 52),
            const SizedBox(width: 14),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(s.name, style: TextStyle(color: c.ink, fontSize: 20, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Wrap(spacing: 6, runSpacing: 6, children: [
                Pill(s.word, toneColor(context, s.tone)),
                if (s.updates > 0) Pill(s.updates == 1 ? '1 newer image' : '${s.updates} newer images', c.warn),
                if (s.autoUpdate && !s.autoUpdateHeld) Pill('Updated automatically', c.muted),
              ]),
              if (s.by.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text('Saved by ${s.by}', style: TextStyle(color: c.muted, fontSize: 12.5))),
            ])),
          ])),
          if (s.autoUpdateHeld) Padding(padding: const EdgeInsets.only(top: 12), child: Notice(
              'Its last automatic update was rolled back: it did not stay up, so it runs its previous images again. It is tried again when there is yet another version, or from the web panel (Containers, Automatic updates, Try again).',
              color: c.warn)),
          if (s.updates > 0 && !s.autoUpdateHeld) Padding(padding: const EdgeInsets.only(top: 12),
              child: Notice('Newer images are available. Update downloads them and makes again the containers they belong to.', color: c.warn)),
          if (error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Notice(error!)),
          if (widget.canAct) Padding(padding: const EdgeInsets.only(top: 12), child: Wrap(spacing: 10, runSpacing: 10, children: [
            _button('deploy', Icons.play_arrow_rounded, 'Deploy', filled: s.down),
            _button('update', Icons.upgrade_rounded, 'Update', filled: !s.down && s.updates > 0),
            if (!s.down) _button('down', Icons.stop_rounded, 'Take down', red: true),
          ])),
          if (widget.canBackups) Padding(padding: const EdgeInsets.only(top: 10), child: OutlinedButton.icon(   // panel 6.95.0
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ContainerBackupsPage(client: widget.client, serverName: widget.serverName,
                  kind: 'stack', name: s.name, guard: widget.guard, onRevoked: widget.onRevoked))),
              icon: const Icon(Icons.inventory_2_outlined), label: const Text('Backups'))),
          if (j != null) Padding(padding: const EdgeInsets.only(top: 12), child: Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              if (j.running) const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              else Icon(j.ok ? Icons.check_circle_rounded : Icons.error_rounded, color: j.ok ? c.ok : c.bad, size: 18),
              const SizedBox(width: 8),
              Expanded(child: Text(j.running ? '${j.title}…' : j.ok ? '${j.title}: done.' : '${j.title}: failed.',
                  style: TextStyle(color: c.ink, fontWeight: FontWeight.w700))),
            ]),
            if (!j.running && !j.ok && j.error.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(j.error, style: TextStyle(color: c.bad, fontSize: 12.5))),
            if (j.lines.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: SelectableText(
                (j.lines.length > 12 ? j.lines.sublist(j.lines.length - 12) : j.lines).join('\n'),
                style: TextStyle(color: c.muted, fontFamily: 'monospace', fontSize: 11.5, height: 1.35))),
          ]))),
          if (s.vpn.isNotEmpty) ...[                       // panel 6.87.0: its ports on the Quick VPN
            const SectionTitle('Open over the VPN'),
            Panel(padding: const EdgeInsets.symmetric(vertical: 4), child: Column(children: [
              for (final v in s.vpn) ListTile(
                leading: Icon(Icons.vpn_lock_rounded, color: c.ok),
                title: SelectableText(v, style: TextStyle(color: c.ink, fontWeight: FontWeight.w600)),
                subtitle: Wrap(spacing: 8, children: [
                  for (final scheme in ['https', 'http']) TextButton(
                      onPressed: () => launchUrl(Uri.parse('$scheme://$v'), mode: LaunchMode.externalApplication), child: Text('Open $scheme')),
                ]),
                trailing: IconButton(tooltip: 'Copy', icon: const Icon(Icons.copy_rounded), onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: v));
                  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Copied')));
                }),
              ),
            ])),
          ],
          const SectionTitle('Containers'),
          if (s.containers.isEmpty) Notice(s.down ? 'Nothing of it runs: it was never deployed, or it was taken down.' : 'No containers.', color: c.muted)
          else Panel(padding: const EdgeInsets.symmetric(vertical: 4), child: Column(children: [
            for (var i = 0; i < s.containers.length; i++) ...[
              if (i > 0) const Divider(height: 1, indent: 16),
              _container(context, s.containers[i]),
            ],
          ])),
          if (s.services.isNotEmpty) ...[
            const SectionTitle('Services in its file'),
            Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final v in s.services) Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: Text(
                  '${v.service}: ${v.image}${v.ports.isEmpty ? '' : '\n   ${v.ports.join(', ')}'}', style: TextStyle(color: c.ink, fontSize: 13))),
            ])),
          ],
          const SectionTitle('Log'),
          Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            for (final t in stackTails) ChoiceChip(label: Text('$t lines'), selected: tail == t, onSelected: (_) {
              setState(() { tail = t; logLoading = true; });
              _loadLog(first: true);
            }),
            FilterChip(label: const Text('Follow'), selected: follow, onSelected: (v) {
              setState(() => follow = v);
              if (v) { _loadLog(); } else { _logTimer?.cancel(); }
            }),
            FilterChip(label: const Text('Times'), selected: times, onSelected: (v) => setState(() => times = v)),
          ]),
          const SizedBox(height: 8),
          if (logError != null) Notice(logError!),
          Container(
            width: double.infinity,
            constraints: const BoxConstraints(minHeight: 120),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: c.ink.withAlpha(10), borderRadius: BorderRadius.circular(14), border: Border.all(color: c.border)),
            child: logLoading && lines.isEmpty
                ? const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator()))
                : lines.isEmpty
                    ? Text('The log is empty.', style: TextStyle(color: c.muted, fontSize: 12.5))
                    : SelectableText.rich(TextSpan(children: [
                        for (final l in lines.length > 600 ? lines.sublist(lines.length - 600) : lines) ...[
                          if (times && l.line.at != null) TextSpan(text: '${_clock(l.line.at!)}  ', style: TextStyle(color: c.muted)),
                          if (l.service.isNotEmpty) TextSpan(text: '${l.service}  ', style: TextStyle(color: c.brand)),
                          TextSpan(text: '${l.line.text}\n'),
                        ],
                      ]), style: TextStyle(color: c.ink, fontFamily: 'monospace', fontSize: 11.5, height: 1.35)),
          ),
          Padding(padding: const EdgeInsets.only(top: 6), child: Text(
              '${lines.length > 600 ? 'The last 600 of ${lines.length} lines. ' : ''}${follow ? 'New lines appear every 3 seconds.' : 'Pull down to refresh.'}',
              style: TextStyle(color: c.muted, fontSize: 12))),
        ]),
      ),
    );
  }

  Widget _container(BuildContext context, StackContainer x) {
    final c = context.c;
    final r = x.row;
    return ListTile(
      title: Row(children: [
        Flexible(child: Text(x.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.ink, fontWeight: FontWeight.w600))),
        const SizedBox(width: 8),
        Pill(r.word, toneColor(context, r.tone)),
        if (x.hasUpdate) ...[const SizedBox(width: 6), Flexible(child: Pill(r.updateWord, c.warn))],
      ]),
      subtitle: Text('${x.service} · ${x.image}${x.status.isEmpty ? '' : '\n${x.status}'}', style: TextStyle(color: c.muted, fontSize: 12.5)),
      trailing: Icon(Icons.chevron_right_rounded, color: c.muted),
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ContainerPage(
          client: widget.client, serverName: widget.serverName, id: x.id, first: r, canAct: widget.canActContainers, canBackups: widget.canBackups, guard: widget.guard, onRevoked: widget.onRevoked)))
          .then((_) => _reload()),
    );
  }

  String _clock(DateTime t) {
    final l = t.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(l.hour)}:${two(l.minute)}:${two(l.second)}';
  }
}
