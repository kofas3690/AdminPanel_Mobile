import 'dart:async';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'api.dart';
import 'backups.dart' show newIdempotencyKey;
import 'cbackups_page.dart';
import 'confirm.dart';
import 'containers.dart';
import 'safety.dart';
import 'ui.dart';

/// Docker containers (panel 6.79.0; app 0.49.0): the list with app logos and live use, one container's details and its log
/// (followed live), and Start, Stop and Restart for operators and administrators on a full phone. Nothing else Docker can
/// do is offered on the phone: no new containers, no removal, no console, and no values of variables.
class ContainersPage extends StatefulWidget {
  final PanelClient client;
  final String serverName;
  final bool canAct;
  final bool canBackups; // panel 6.95.0: administrators on a full phone
  final Guard guard;
  final Future<void> Function() onRevoked;
  const ContainersPage({super.key, required this.client, required this.serverName, required this.canAct, required this.guard, required this.onRevoked, this.canBackups = false});
  @override
  State<ContainersPage> createState() => _ContainersPageState();
}

Color toneColor(BuildContext context, String tone) {
  final c = context.c;
  return switch (tone) { 'ok' => c.ok, 'warn' => c.warn, 'bad' => c.bad, _ => c.muted };
}

class _ContainersPageState extends State<ContainersPage> {
  ContainerList? list;
  String? error;
  bool loading = true, stoppedOnly = false, updatesOnly = false;
  String q = '';
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _load();
    _tick = Timer.periodic(const Duration(seconds: 15), (_) => _load(quiet: true)); // live use, while the screen is open
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _load({bool quiet = false}) async {
    try {
      final x = await widget.client.containers(stats: true);
      if (mounted) setState(() { list = x; error = null; });
    } catch (e) {
      if (e is ApiError && e.unauthorised) { _tick?.cancel(); await widget.onRevoked(); return; }
      if (mounted && !quiet) setState(() => error = e is ApiError ? e.message : 'Could not load the containers.');
    }
    if (mounted) setState(() => loading = false);
  }

  void _open(ContainerRow r) => Navigator.push(context, MaterialPageRoute(builder: (_) => ContainerPage(
      client: widget.client, serverName: widget.serverName, id: r.id, first: r, canAct: widget.canAct, canBackups: widget.canBackups, guard: widget.guard, onRevoked: widget.onRevoked)))
      .then((_) => _load(quiet: true));

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final x = list;
    final rows = x?.filter(q, stoppedOnly: stoppedOnly, updatesOnly: updatesOnly) ?? const <ContainerRow>[];
    return Scaffold(
      appBar: plainBar(),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 28), children: [
          PageHeading('Containers', subtitle: x == null ? widget.serverName : '${widget.serverName} - ${x.headline}'),
          if (error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(error!)),
          if (loading && x == null) const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
          if (x != null && x.running && x.containers.isNotEmpty) ...[
            Row(children: [
              Expanded(child: StatTile(icon: Icons.play_circle_outline_rounded, color: c.ok, value: '${x.countRunning}', caption: 'Running',
                  onTap: () => setState(() => stoppedOnly = false))),
              const SizedBox(width: 10),
              Expanded(child: StatTile(icon: Icons.stop_circle_outlined, color: x.countStopped > 0 ? c.bad : c.muted, value: '${x.countStopped}', caption: 'Stopped',
                  onTap: () => setState(() => stoppedOnly = !stoppedOnly))),
            ]),
            if (x.countUpdates > 0) Padding(padding: const EdgeInsets.only(top: 10), child: StatTile(   // panel 6.80.0
                icon: Icons.upgrade_rounded, color: c.warn, value: '${x.countUpdates}',
                caption: x.countUpdates == 1 ? 'container has a newer image' : 'containers have a newer image',
                onTap: () => setState(() => updatesOnly = !updatesOnly))),
            if (x.countUnhealthy > 0) Padding(padding: const EdgeInsets.only(top: 10),
                child: Notice('${x.countUnhealthy} running ${x.countUnhealthy == 1 ? 'container fails' : 'containers fail'} its health check.', color: c.warn)),
            const SizedBox(height: 12),
            TextField(
              onTapOutside: (_) => hideKeyboard(), textInputAction: TextInputAction.search,
              decoration: const InputDecoration(hintText: 'Search by name, image or project', prefixIcon: Icon(Icons.search_rounded)),
              onChanged: (v) => setState(() => q = v),
            ),
            if (stoppedOnly || updatesOnly) Padding(padding: const EdgeInsets.only(top: 8), child: Wrap(spacing: 8, children: [
              if (stoppedOnly) InputChip(label: const Text('Stopped only'), onDeleted: () => setState(() => stoppedOnly = false)),
              if (updatesOnly) InputChip(label: const Text('Newer image only'), onDeleted: () => setState(() => updatesOnly = false)),
            ])),
            const SizedBox(height: 12),
            if (rows.isEmpty) Padding(padding: const EdgeInsets.all(24), child: Center(child: Text('No container matches.', style: TextStyle(color: c.muted)))),
            if (rows.isNotEmpty) Panel(padding: const EdgeInsets.symmetric(vertical: 4), child: Column(children: [
              for (var i = 0; i < rows.length; i++) ...[
                if (i > 0) const Divider(height: 1, indent: 68),
                _row(context, rows[i]),
              ],
            ])),
          ],
          if (x != null && x.running && x.containers.isEmpty) Notice('No containers on this server yet. Start one from the Containers page of the web panel.', color: c.muted),
          if (x != null && !x.running) Notice(x.installed ? '${x.headline}. Start the docker service on the Services screen.' : '${x.headline}.', color: c.muted),
          Padding(padding: const EdgeInsets.only(top: 14), child: Text(
              'CPU and memory are refreshed every 15 seconds while this screen is open. New containers, removing and the console are on the web panel.',
              style: TextStyle(color: c.muted, fontSize: 12.5))),
        ]),
      ),
    );
  }

  Widget _row(BuildContext context, ContainerRow r) {
    final c = context.c;
    final sub = [r.image, if (r.useWords != null) r.useWords!, if (r.project.isNotEmpty) 'Compose: ${r.project}',
      for (final v in r.vpn) 'On the VPN: $v'].join('\n');
    return ListTile(
      leading: ContainerLogo(client: widget.client, name: r.icon, color: toneColor(context, r.tone)),
      title: Row(children: [
        Flexible(child: Text(r.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.ink, fontWeight: FontWeight.w700, fontSize: 15))),
        const SizedBox(width: 8),
        Pill(r.word, toneColor(context, r.tone)),
        if (r.hasUpdate) ...[const SizedBox(width: 6), Flexible(child: Pill(r.updateWord, c.warn))],
      ]),
      subtitle: r.open.isEmpty
          ? Text(sub, maxLines: 4, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.muted, fontSize: 12.5))
          : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(sub, maxLines: 4, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.muted, fontSize: 12.5)),
              const SizedBox(height: 4),
              Wrap(spacing: 6, runSpacing: 4, children: [for (final l in r.open) OpenChip(link: l, panelHost: widget.client.host)]),   // panel 7.9.25
            ]),
      trailing: Icon(Icons.chevron_right_rounded, color: c.muted),
      onTap: () => _open(r),
    );
  }
}

/// Opens one of a container's ports in the phone's browser (panel 7.9.25), like the web panel's Open buttons.
/// A long press shows the address.
class OpenChip extends StatelessWidget {
  final OpenLink link;
  final String panelHost;
  const OpenChip({super.key, required this.link, required this.panelHost});
  @override
  Widget build(BuildContext context) {
    final c = context.c, u = link.uri(panelHost);
    return ActionChip(
      avatar: Icon(link.vpn ? Icons.vpn_lock_rounded : Icons.open_in_new_rounded, size: 16, color: link.vpn ? c.ok : c.brand),
      label: Text(link.label, style: const TextStyle(fontSize: 12.5)),
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      tooltip: u.toString(),
      onPressed: () async {
        final ok = await launchUrl(u, mode: LaunchMode.externalApplication);
        if (!ok && context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not open $u')));
        }
      },
    );
  }
}

/// The app's logo when the panel has one, else a box icon in the state's colour. Logos are kept for as long as the app
/// runs (they do not change), so each is asked for once per server.
class ContainerLogo extends StatefulWidget {
  final PanelClient client;
  final String? name;
  final Color color;
  final double size;
  const ContainerLogo({super.key, required this.client, required this.name, required this.color, this.size = 42});
  @override
  State<ContainerLogo> createState() => _ContainerLogoState();

  static final Map<String, Future<Uint8List?>> _cache = {};
  static Future<Uint8List?> load(PanelClient client, String name) =>
      _cache.putIfAbsent('${client.host}|$name', () => client.containerLogo(name).catchError((_) => null));
}

class _ContainerLogoState extends State<ContainerLogo> {
  Uint8List? png;

  @override
  void initState() {
    super.initState();
    _get();
  }

  @override
  void didUpdateWidget(ContainerLogo old) {
    super.didUpdateWidget(old);
    if (old.name != widget.name) { png = null; _get(); }
  }

  Future<void> _get() async {
    final n = widget.name;
    if (n == null) return;
    final b = await ContainerLogo.load(widget.client, n);
    if (mounted && widget.name == n) setState(() => png = b);
  }

  @override
  Widget build(BuildContext context) {
    final b = png;
    if (b == null) return IconBadge(Icons.view_in_ar_rounded, widget.color, size: widget.size);
    return Container(
      width: widget.size, height: widget.size, padding: EdgeInsets.all(widget.size * 0.14),
      decoration: BoxDecoration(color: context.c.ink.withAlpha(14), borderRadius: BorderRadius.circular(widget.size * 0.3)),
      child: Image.memory(b, fit: BoxFit.contain, gaplessPlayback: true,
          errorBuilder: (_, __, ___) => Icon(Icons.view_in_ar_rounded, color: widget.color, size: widget.size * 0.52)),
    );
  }
}

/// One container: its state and settings, its log (followed every 3 seconds while Follow is on), and the three buttons.
class ContainerPage extends StatefulWidget {
  final PanelClient client;
  final String serverName, id;
  final ContainerRow? first; // the row from the list, shown while the details load
  final bool canAct;
  final bool canBackups; // panel 6.95.0: its backups, back up now, put back
  final Guard guard;
  final Future<void> Function() onRevoked;
  const ContainerPage({super.key, required this.client, required this.serverName, required this.id, this.first, required this.canAct, required this.guard, required this.onRevoked, this.canBackups = false});
  @override
  State<ContainerPage> createState() => _ContainerPageState();
}

class _ContainerPageState extends State<ContainerPage> {
  ContainerDetail? d;
  String? error, done, busy, logError;
  List<LogLine> lines = [];
  int tail = 100, since = 0;
  bool follow = true, logLoading = true, times = false;
  Timer? _logTimer;
  final Map<String, String> _keys = {}; // action -> Idempotency-Key, kept for a retry of the same press
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _load();
    _loadLog(first: true);
  }

  @override
  void dispose() {
    _logTimer?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final x = await widget.client.container(widget.id);
      if (mounted) setState(() { d = x; error = null; });
    } catch (e) {
      if (e is ApiError && e.unauthorised) { await widget.onRevoked(); return; }
      if (mounted) setState(() => error = e is ApiError ? e.message : 'Could not load the container.');
    }
  }

  Future<void> _loadLog({bool first = false}) async {
    _logTimer?.cancel();
    try {
      final x = await widget.client.containerLog(widget.id, tail: tail, since: first ? 0 : since);
      if (!mounted) return;
      setState(() {
        lines = first ? x.lines : [...lines, ...newerLines(lines, x.lines)];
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
    final x = d;
    final name = x?.name ?? widget.first?.name ?? 'the container';
    final ok = await confirmAction(context, widget.guard, ConfirmSpec(
      title: switch (action) { 'stop' => 'Stop $name?', 'restart' => 'Restart $name?', _ => 'Start $name?' },
      action: switch (action) { 'stop' => 'Stop', 'restart' => 'Restart', _ => 'Start' },
      authReason: '${action[0].toUpperCase()}${action.substring(1)} $name on ${widget.serverName}',
      destructive: action == 'stop',
      needs: (c) => c.containerActions,
      impacts: switch (action) {
        'stop' => [
            'Whatever $name serves is unavailable until it is started again.',
            if (x != null && x.restartPolicy != '' && x.restartPolicy != 'no') 'Docker does not start it again by itself after a stop, even with its restart policy (${x.restartPolicy}), until the server or Docker restarts.',
            'Its data in volumes and folders stays.',
          ],
        'restart' => ['$name stops and starts again: whatever it serves is unavailable for a moment.', 'Its data in volumes and folders stays.'],
        _ => ['$name starts with the settings it already has.'],
      },
    ));
    if (!ok || !mounted) return;
    setState(() { busy = action; done = null; error = null; });
    final key = _keys[action] ??= newIdempotencyKey();
    try {
      final r = await widget.client.containerAction(widget.id, action, key);
      _keys.remove(action);
      if (mounted) setState(() => done = switch (r.action) { 'stop' => 'Stopped.', 'restart' => 'Restarted.', _ => 'Started.' });
      await _load();
      if (follow) _loadLog();
    } on ApiError catch (e) {
      if (e.status != 0) _keys.remove(action); // the server answered: a new press is a new action
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) setState(() => error = 'Could not reach the server.');
    } finally {
      if (mounted) setState(() => busy = null);
    }
  }

  String _when(String iso) {
    final t = DateTime.tryParse(iso);
    if (t == null || t.year < 2000) return '';
    final l = t.toLocal(), ago = DateTime.now().difference(t);
    final a = ago.inSeconds < 120 ? '${ago.inSeconds} s' : ago.inMinutes < 120 ? '${ago.inMinutes} min' : ago.inHours < 48 ? '${ago.inHours} h' : '${ago.inDays} days';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${l.year}-${two(l.month)}-${two(l.day)} ${two(l.hour)}:${two(l.minute)} ($a ago)';
  }

  Widget _facts(BuildContext context, List<(String, String)> rows) {
    final c = context.c;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final f in rows) if (f.$2.isNotEmpty)
        Padding(padding: const EdgeInsets.only(top: 3), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 118, child: Text(f.$1, style: TextStyle(color: c.muted, fontSize: 13))),
          Expanded(child: SelectableText(f.$2, style: TextStyle(color: c.ink, fontSize: 13))),
        ])),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final x = d, r = widget.first;
    final name = x?.name ?? r?.name ?? widget.id.substring(0, 12);
    final running = x?.running ?? r?.running ?? false;
    final tone = x == null ? (r?.tone ?? 'muted') : ContainerRow(id: x.id, state: x.status, health: x.health).tone;
    final word = x == null ? (r?.word ?? '') : ContainerRow(id: x.id, state: x.status, health: x.health).word;
    return Scaffold(
      appBar: plainBar(),
      body: RefreshIndicator(
        onRefresh: () async { await _load(); await _loadLog(first: true); },
        child: ListView(controller: _scroll, padding: const EdgeInsets.fromLTRB(16, 4, 16, 28), children: [
          Panel(child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ContainerLogo(client: widget.client, name: x?.icon ?? r?.icon, color: toneColor(context, tone), size: 52),
            const SizedBox(width: 14),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, style: TextStyle(color: c.ink, fontSize: 20, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              if (word.isNotEmpty) Pill(word, toneColor(context, tone)),
              const SizedBox(height: 6),
              Text(x?.image ?? r?.image ?? '', style: TextStyle(color: c.muted, fontSize: 12.5)),
            ])),
          ])),
          if (x != null && x.update != null && x.update!.waiting) Padding(padding: const EdgeInsets.only(top: 12),   // panel 6.80.0
              child: Notice(updateHint(x.update!.status, project: x.composeProject), color: c.warn)),
          if (error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Notice(error!)),
          if (done != null) Padding(padding: const EdgeInsets.only(top: 12), child: Notice(done!, color: c.ok)),
          if (widget.canAct) Padding(padding: const EdgeInsets.only(top: 12), child: Row(children: [
            Expanded(child: running
                ? OutlinedButton.icon(
                    onPressed: busy != null ? null : () => _act('stop'),
                    style: OutlinedButton.styleFrom(foregroundColor: c.bad),
                    icon: busy == 'stop' ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.stop_rounded),
                    label: const Text('Stop'))
                : FilledButton.icon(
                    onPressed: busy != null ? null : () => _act('start'),
                    icon: busy == 'start' ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.play_arrow_rounded),
                    label: const Text('Start'))),
            const SizedBox(width: 10),
            Expanded(child: OutlinedButton.icon(
                onPressed: busy != null ? null : () => _act('restart'),
                icon: busy == 'restart' ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.restart_alt_rounded),
                label: const Text('Restart'))),
          ])),
          if (widget.canBackups && (x?.name ?? r?.name) != null) Padding(padding: const EdgeInsets.only(top: 10), child: SizedBox(width: double.infinity, child: OutlinedButton.icon(   // panel 6.95.0
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ContainerBackupsPage(client: widget.client, serverName: widget.serverName,
                  kind: 'container', name: name, guard: widget.guard, onRevoked: widget.onRevoked))),
              icon: const Icon(Icons.inventory_2_outlined), label: const Text('Backups')))),
          if (x != null && x.open.isNotEmpty) ...[                         // panel 7.9.25: open its ports in the browser
            const SectionTitle('Open'),
            Panel(padding: const EdgeInsets.symmetric(vertical: 4), child: Column(children: [
              for (final l in x.open) ListTile(
                leading: Icon(l.vpn ? Icons.vpn_lock_rounded : Icons.open_in_new_rounded, color: l.vpn ? c.ok : c.brand),
                title: Text(l.uri(widget.client.host).toString(), style: TextStyle(color: c.ink, fontWeight: FontWeight.w600)),
                subtitle: l.vpn ? Text('Your phone must be on the Quick VPN.', style: TextStyle(color: c.muted, fontSize: 12.5)) : null,
                onTap: () => launchUrl(l.uri(widget.client.host), mode: LaunchMode.externalApplication),
                trailing: IconButton(tooltip: 'Copy', icon: const Icon(Icons.copy_rounded), onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: l.uri(widget.client.host).toString()));
                  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Copied')));
                }),
              ),
            ])),
          ],
          if (x != null && x.open.isEmpty && x.ports.any((p) => p.vpn != null)) ...[       // panel 6.82.0: open it over Quick VPN (an older panel)
            const SectionTitle('Open over the VPN'),
            Panel(padding: const EdgeInsets.symmetric(vertical: 4), child: Column(children: [
              for (final p in x.ports.where((p) => p.vpn != null)) ListTile(
                leading: Icon(Icons.vpn_lock_rounded, color: c.ok),
                title: SelectableText(p.vpn!, style: TextStyle(color: c.ink, fontWeight: FontWeight.w600)),
                subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Port ${p.container} in the container. Your phone must be on the Quick VPN. Some apps answer on https, others on http.',
                      style: TextStyle(color: c.muted, fontSize: 12.5)),
                  Wrap(spacing: 8, children: [
                    for (final scheme in ['https', 'http']) TextButton(
                        onPressed: () => launchUrl(Uri.parse('$scheme://${p.vpn}'), mode: LaunchMode.externalApplication), child: Text('Open $scheme')),
                  ]),
                ]),
                trailing: IconButton(tooltip: 'Copy', icon: const Icon(Icons.copy_rounded), onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: p.vpn!));
                  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Copied')));
                }),
              ),
            ])),
          ],
          if (x != null) ...[
            const SectionTitle('Overview'),
            Panel(child: _facts(context, [
              (running ? 'Up since' : 'Ended', _when(running ? x.started : x.finished)),
              ('Exit code', x.exitWords ?? ''),
              ('Error', x.error),
              ('Health', x.health),
              ('Restarts', (x.restarts ?? 0) > 0 ? '${x.restarts}' : ''),
              ('Restart policy', x.restartPolicy.isEmpty || x.restartPolicy == 'no' ? 'never restarted by Docker' : x.restartPolicy),
              ('Compose', x.composeProject),
              ('Ports', x.portWords.isEmpty ? 'none published' : x.portWords.join('\n')),
              ('Limits', x.limitWords),
              ('Runs as', x.user.isEmpty ? 'root (the image\'s default)' : x.user),
              ('Command', x.command.join(' ')),
              ('Created', _when(x.created)),
              ('Id', x.id.substring(0, 12)),
            ])),
            if (x.privileged) Padding(padding: const EdgeInsets.only(top: 10), child: Notice('This container runs privileged: it has almost the same power over the server as root.', color: c.warn)),
          ],
          SectionTitle('Log'),
          Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            for (final t in containerTails) ChoiceChip(label: Text('$t lines'), selected: tail == t, onSelected: (_) {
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
                          if (times && l.at != null) TextSpan(text: '${_clock(l.at!)}  ', style: TextStyle(color: c.muted)),
                          TextSpan(text: '${l.text}\n'),
                        ],
                      ]), style: TextStyle(color: c.ink, fontFamily: 'monospace', fontSize: 11.5, height: 1.35)),
          ),
          Padding(padding: const EdgeInsets.only(top: 6), child: Text(
              '${lines.length > 600 ? 'The last 600 of ${lines.length} lines. ' : ''}${follow ? 'New lines appear every 3 seconds.' : 'Pull down to refresh.'}',
              style: TextStyle(color: c.muted, fontSize: 12))),
          if (x != null) ...[
            if (x.mounts.isNotEmpty) ...[
              const SectionTitle('Storage'),
              Panel(child: _facts(context, [for (final m in x.mounts) (m.destination, '${m.from}${m.rw ? '' : ' (read only)'}')])),
            ],
            if (x.networks.isNotEmpty) ...[
              const SectionTitle('Networks'),
              Panel(child: _facts(context, [for (final n in x.networks) (n.name, [n.ip, if (n.gateway.isNotEmpty) 'gateway ${n.gateway}'].where((s) => s.isNotEmpty).join(', '))])),
            ],
            if (x.envNames.isNotEmpty) ...[
              const SectionTitle('Variables'),
              Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Wrap(spacing: 6, runSpacing: 6, children: [for (final e in x.envNames) Chip(label: Text(e, style: const TextStyle(fontSize: 12)), visualDensity: VisualDensity.compact)]),
                const SizedBox(height: 8),
                Text('Only the names: values can be passwords, so they never come to the phone. Administrators see them on the web panel.',
                    style: TextStyle(color: c.muted, fontSize: 12.5)),
              ])),
            ],
          ],
        ]),
      ),
    );
  }

  String _clock(DateTime t) {
    final l = t.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(l.hour)}:${two(l.minute)}:${two(l.second)}';
  }
}
