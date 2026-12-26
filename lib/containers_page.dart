import 'dart:async';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'api.dart';
import 'backups.dart' show newIdempotencyKey;
import 'cbackups_page.dart';
import 'confirm.dart';
import 'container_history_view.dart';
import 'container_runs_view.dart';
import 'update_all_view.dart';
import 'containers.dart';
import 'versions.dart';
import 'versions_view.dart';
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
  final bool hasHistory, canSchedule; // panel 7.9.27: the History section; change or end a schedule (administrators on a full phone)
  final bool canRecreate; // panel 7.9.28: Recreate with the newest image (administrators on a full phone)
  final bool hasRuns; // panel 7.9.30: the runs of a container on a schedule
  final bool canLimits; // panel 7.9.37: a job's time limit and retries (administrators on a full phone)
  final String? openName; // open this container's screen once the list is loaded (a tapped container_job_failed alert)
  final bool hasUpdateAll, canUpdateAll; // panel 7.9.33: Update all, and may this phone start it
  final bool hasVersions; // panel 7.9.107: newer versions of each image, and Change version (administrators on a full phone)
  final Guard guard;
  final Future<void> Function() onRevoked;
  const ContainersPage({super.key, required this.client, required this.serverName, required this.canAct, required this.guard, required this.onRevoked, this.canBackups = false,
      this.hasHistory = false, this.canSchedule = false, this.canRecreate = false, this.hasRuns = false, this.canLimits = false, this.openName,
      this.hasUpdateAll = false, this.canUpdateAll = false, this.hasVersions = false});
  @override
  State<ContainersPage> createState() => _ContainersPageState();
}

Color toneColor(BuildContext context, String tone) {
  final c = context.c;
  return switch (tone) { 'ok' => c.ok, 'warn' => c.warn, 'bad' => c.bad, _ => c.muted };
}

class _ContainersPageState extends State<ContainersPage> {
  ContainerList? list;
  ContainerVersions? versions; // panel 7.9.107
  String? error;
  bool loading = true, stoppedOnly = false, updatesOnly = false;
  String q = '';
  Timer? _tick;
  bool _openedName = false;

  @override
  void initState() {
    super.initState();
    _load();
    _loadVersions();
    _tick = Timer.periodic(const Duration(seconds: 15), (_) => _load(quiet: true)); // live use, while the screen is open
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _loadVersions() async {
    if (!widget.hasVersions) return;
    try {
      final v = await widget.client.containerVersions();
      if (mounted) setState(() => versions = v);
    } catch (_) {} // the list works without them
  }

  Future<void> _load({bool quiet = false}) async {
    try {
      final x = await widget.client.containers(stats: true);
      if (mounted) setState(() { list = x; error = null; });
      final want = widget.openName;
      if (mounted && want != null && want.isNotEmpty && !_openedName) {
        _openedName = true;
        final hit = x.containers.where((r) => r.name == want).firstOrNull;
        if (hit != null) _open(hit);
      }
    } catch (e) {
      if (e is ApiError && e.unauthorised) { _tick?.cancel(); await widget.onRevoked(); return; }
      if (mounted && !quiet) setState(() => error = e is ApiError ? e.message : 'Could not load the containers.');
    }
    if (mounted) setState(() => loading = false);
  }

  void _open(ContainerRow r) => Navigator.push(context, MaterialPageRoute(builder: (_) => ContainerPage(
      client: widget.client, serverName: widget.serverName, id: r.id, first: r, canAct: widget.canAct, canBackups: widget.canBackups, guard: widget.guard, onRevoked: widget.onRevoked,
      hasHistory: widget.hasHistory, canSchedule: widget.canSchedule, canRecreate: widget.canRecreate, hasRuns: widget.hasRuns, canLimits: widget.canLimits,
      hasVersions: widget.hasVersions, initialVersion: versions?.of(r.id))))
      .then((_) { _load(quiet: true); _loadVersions(); });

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
            if (widget.hasUpdateAll) UpdateAllCard(key: const ValueKey('update-all'), client: widget.client, serverName: widget.serverName, count: x.countUpdates,     // panel 7.9.33
                canStart: widget.canUpdateAll, guard: widget.guard, onRevoked: widget.onRevoked, onEnded: () => _load(quiet: true)),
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
    final sc = r.schedule;                                     // panel 7.9.27
    final sub = [r.image, if (sc != null) 'Runs ${sc.words}${sc.next.isEmpty ? '' : '; next ${sc.next}'}', if (r.useWords != null) r.useWords!,
      if (r.project.isNotEmpty) 'Compose: ${r.project}', for (final v in r.vpn) 'On the VPN: $v'].join('\n');
    return ListTile(
      leading: ContainerLogo(client: widget.client, name: r.icon, color: toneColor(context, r.tone)),
      title: Row(children: [
        Flexible(child: Text(r.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.ink, fontWeight: FontWeight.w700, fontSize: 15))),
        const SizedBox(width: 8),
        Pill(r.word, toneColor(context, r.tone)),
        if (r.hasUpdate) ...[const SizedBox(width: 6), Flexible(child: Pill(r.updateWord, c.warn))],
        if (versions?.of(r.id)?.first case final n?) ...[const SizedBox(width: 6), Flexible(child: Pill('New version ${n.tag}', c.warn))],   // panel 7.9.107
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
  final bool hasHistory, canSchedule; // panel 7.9.27
  final bool canRecreate; // panel 7.9.28
  final bool hasRuns; // panel 7.9.30
  final bool canLimits; // panel 7.9.37
  final bool hasVersions; // panel 7.9.107: Newer versions, Change version
  final ContainerVersion? initialVersion; // from the list (or tests)
  final Guard guard;
  final Future<void> Function() onRevoked;
  const ContainerPage({super.key, required this.client, required this.serverName, required this.id, this.first, required this.canAct, required this.guard, required this.onRevoked, this.canBackups = false,
      this.hasHistory = false, this.canSchedule = false, this.canRecreate = false, this.hasRuns = false, this.canLimits = false, this.hasVersions = false, this.initialVersion});
  @override
  State<ContainerPage> createState() => _ContainerPageState();
}

class _ContainerPageState extends State<ContainerPage> {
  late String id = widget.id; // a Recreate (panel 7.9.28) gives the container a new id: this screen follows it
  RecreateJob? job;
  late ContainerVersion? ver = widget.initialVersion; // panel 7.9.107
  String? changingTo; // the version a running job changes it to
  Timer? _jobTimer;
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
    if (widget.hasVersions && ver == null) _loadVersion();
  }

  Future<void> _loadVersion() async {
    try {
      final v = await widget.client.containerVersions();
      if (mounted) setState(() => ver = v.of(id));
    } catch (_) {} // the screen works without it
  }

  /// Change version (panel 7.9.107): the container made again on [n]'s tag with the same settings, watched for a minute and
  /// put back if it does not stay up; followed as a Recreate job.
  Future<void> _changeVersion(NewerVersion n) async {
    final x = d, v = ver;
    if (x == null || v == null) return;
    final ok = await confirmAction(context, widget.guard, ConfirmSpec(
      title: 'Change ${x.name} to ${n.tag}?',
      action: 'Change version',
      authReason: 'Change ${x.name} to ${n.tag} on ${widget.serverName}',
      needs: (c) => c.containerRecreate,
      impacts: [
        '${v.repo}:${n.tag} is downloaded (this can take minutes), then ${x.name} is ${x.running ? 'stopped and ' : ''}made again on it with the same settings.',
        'It is watched for a minute: if it stops, restarts or fails its health check, the old one (${v.tag}) is put back.',
        'Its data in volumes and folders stays.',
        if (n.kind == 'major') 'A new major version can change how the app keeps its data. Read its release notes, and have a backup, before you go ahead.',
      ],
    ));
    if (!ok || !mounted) return;
    setState(() { busy = 'version'; error = null; done = null; job = null; changingTo = n.tag; });
    final key = _keys['version:${n.tag}'] ??= newIdempotencyKey();
    try {
      final j = await widget.client.containerChangeVersion(id, n.tag, key);
      _keys.remove('version:${n.tag}');
      _followJob(j);
    } on ApiError catch (e) {
      if (e.status != 0) _keys.remove('version:${n.tag}');
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (mounted) setState(() { error = e.message; busy = null; changingTo = null; });
    } catch (_) {
      if (mounted) setState(() { error = 'Could not reach the server.'; busy = null; changingTo = null; });
    }
  }

  @override
  void dispose() {
    _logTimer?.cancel();
    _jobTimer?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final x = await widget.client.container(id);
      if (mounted) setState(() { d = x; error = null; });
    } catch (e) {
      if (e is ApiError && e.unauthorised) { await widget.onRevoked(); return; }
      if (mounted) setState(() => error = e is ApiError ? e.message : 'Could not load the container.');
    }
  }

  Future<void> _loadLog({bool first = false}) async {
    _logTimer?.cancel();
    try {
      final x = await widget.client.containerLog(id, tail: tail, since: first ? 0 : since);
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
      final r = await widget.client.containerAction(id, action, key);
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

  /// Recreate (panel 7.9.28; the web's Recreate): the newest version of its image, the same settings, followed as a job.
  Future<void> _recreate() async {
    final x = d;
    if (x == null) return;
    final sc = x.schedule;
    final ok = await confirmAction(context, widget.guard, ConfirmSpec(
      title: 'Recreate ${x.name}?',
      action: 'Recreate',
      authReason: 'Recreate ${x.name} on ${widget.serverName}',
      needs: (c) => c.containerRecreate,
      impacts: [
        'The newest version of ${x.image} is downloaded (this can take minutes). If there is none, nothing changes.',
        if (sc != null) 'It runs on a schedule: it is made again without being started, and its next run uses the new image.'
        else if (x.running) 'If there is one, the container is stopped and made again from it with the same settings: unavailable for a moment.'
        else 'If there is one, the container is made again from it with the same settings, and stays stopped.',
        'Its data in volumes and folders stays. If anything goes wrong, the old container is put back.',
      ],
    ));
    if (!ok || !mounted) return;
    setState(() { busy = 'recreate'; error = null; done = null; job = null; });
    final key = _keys['recreate'] ??= newIdempotencyKey();
    try {
      final j = await widget.client.containerRecreate(id, key);
      _keys.remove('recreate');
      _followJob(j);
    } on ApiError catch (e) {
      if (e.status != 0) _keys.remove('recreate'); // the server answered: a new press is a new recreate
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (mounted) setState(() { error = e.message; busy = null; });
    } catch (_) {
      if (mounted) setState(() { error = 'Could not reach the server.'; busy = null; });
    }
  }

  Future<void> _followJob(String jid) async {
    _jobTimer?.cancel();
    try {
      final j = await widget.client.containerJob(jid);
      if (!mounted) return;
      setState(() => job = j);
      if (j.running) {
        _jobTimer = Timer(const Duration(seconds: 2), () => _followJob(jid));
        return;
      }
      setState(() {
        busy = null;
        if (j.ok && j.newId.isNotEmpty && j.newId != id) id = j.newId; // the old container is gone: show the new one
        if (j.ok) {
          done = changingTo != null ? 'Changed to $changingTo.'
              : j.unchanged ? 'There was no newer version of its image. Nothing was changed.' : 'Recreated with the newest version of its image.';
        }
        if (changingTo != null) { changingTo = null; ver = null; }
      });
      if (widget.hasVersions && ver == null) _loadVersion();
      await _load();
      await _loadLog(first: true);
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (mounted) setState(() { error = e.status == 404 ? 'The panel no longer knows this job (it may have restarted). Pull down to see the container now.' : e.message; busy = null; });
    } catch (_) {
      if (mounted) _jobTimer = Timer(const Duration(seconds: 4), () => _followJob(jid)); // the job goes on on the server; ask again
    }
  }

  /// Change when it runs, or end its schedule (panel 7.9.27; Change schedule on the web).
  Future<void> _schedule({required bool end}) async {
    final x = d, sc = d?.schedule;
    if (x == null || sc == null) return;
    var cal = sc.calendar;
    if (!end) {
      final picked = await _pickSchedule(sc.calendar);
      if (picked == null || !mounted) return;
      if (picked == sc.calendar) { setState(() => done = 'The schedule is unchanged.'); return; }
      cal = picked;
    }
    if (!mounted) return;
    final ok = await confirmAction(context, widget.guard, ConfirmSpec(
      title: end ? 'End the schedule of ${x.name}?' : 'Change when ${x.name} runs?',
      action: end ? 'End schedule' : 'Change',
      authReason: '${end ? 'End the schedule of' : 'Change the schedule of'} ${x.name} on ${widget.serverName}',
      destructive: end,
      needs: (c) => c.containerSchedule,
      impacts: end
          ? ['${x.name} no longer runs ${sc.words}.', 'The container stays: Start runs it once, and a schedule can be set again on the web panel.']
          : ['It runs ${scheduleWords(cal)} instead of ${sc.words}.', if (sc.running) 'The run going on now is not stopped.'],
    ));
    if (!ok || !mounted) return;
    final what = end ? 'off' : cal;
    setState(() { busy = 'schedule'; done = null; error = null; });
    final key = _keys['schedule:$what'] ??= newIdempotencyKey();
    try {
      final r = await widget.client.containerSchedule(id, what, key);
      _keys.remove('schedule:$what');
      if (mounted) setState(() => done = r.schedule == null ? 'The schedule has ended.' : 'It runs ${r.schedule!.words}${r.schedule!.next.isEmpty ? '' : '; next ${r.schedule!.next}'}.');
      await _load();
    } on ApiError catch (e) {
      if (e.status != 0) _keys.remove('schedule:$what');
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) setState(() => error = 'Could not reach the server.');
    } finally {
      if (mounted) setState(() => busy = null);
    }
  }

  /// A job's time limit and retries (panel 7.9.37; Time limit and retries on the web).
  Future<void> _limits() async {
    final x = d, sc = d?.schedule;
    if (x == null || sc == null) return;
    final picked = await _pickLimits(sc);
    if (picked == null || !mounted) return;
    final (t, r, w) = picked;
    if (t == sc.timeout && r == sc.retries && (r == 0 || w == sc.retryWait)) { setState(() => done = 'The time limit and retries are unchanged.'); return; }
    final none = t == 0 && r == 0;
    final ok = await confirmAction(context, widget.guard, ConfirmSpec(
      title: none ? 'No time limit or retries for ${x.name}?' : 'Change the time limit and retries of ${x.name}?',
      action: 'Change',
      authReason: 'Change the time limit and retries of ${x.name} on ${widget.serverName}',
      needs: (c) => c.containerSchedule,
      impacts: [
        t == 0 ? 'A run may take as long as it needs.' : 'A run that takes longer than ${minutesWords(t)} is stopped and counts as failed.',
        r == 0 ? 'A failed run is not tried again; the alert comes at once.' : 'A failed run is tried again up to $r time${r == 1 ? '' : 's'}, ${minutesWords(w)} apart; the alert waits for the last try.',
        if (sc.running) 'The run going on now keeps the limit it started with.',
      ],
    ));
    if (!ok || !mounted) return;
    final k = 'limits:$t:$r:$w';
    setState(() { busy = 'limits'; done = null; error = null; });
    final key = _keys[k] ??= newIdempotencyKey();
    try {
      final res = await widget.client.containerJobLimits(id, timeout: t, retries: r, retryWait: w, key: key);
      _keys.remove(k);
      final s2 = res.schedule;
      if (mounted) setState(() => done = s2 == null ? 'Saved.' : 'Time limit: ${s2.timeoutWords}. Retries: ${s2.retriesWords}.');
      await _load();
    } on ApiError catch (e) {
      if (e.status != 0) _keys.remove(k);
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) setState(() => error = 'Could not reach the server.');
    } finally {
      if (mounted) setState(() => busy = null);
    }
  }

  /// The web Run form's choices: a time limit (none to 1 day), 0 to 3 retries, and minutes between them.
  Future<(int, int, int)?> _pickLimits(ContainerSchedule sc) async {
    var t = jobTimeouts.contains(sc.timeout) ? sc.timeout : 0;
    var r = sc.retries;
    var w = jobRetryWaits.contains(sc.retryWait) ? sc.retryWait : 5;
    final extraT = sc.timeout > 0 && !jobTimeouts.contains(sc.timeout) ? sc.timeout : null; // a limit set some other way stays a choice
    if (extraT != null) t = extraT;
    return showAppSheet<(int, int, int)>(context: context, showDragHandle: true, isScrollControlled: true, builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Time limit and retries', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text('A run that takes longer than its time limit is stopped and counts as failed. A failed run can be tried again; the alert waits for the last try.',
              style: TextStyle(color: ctx.c.muted, fontSize: 13)),
          const SizedBox(height: 8),
          DropdownButtonFormField<int>(
            initialValue: t, decoration: const InputDecoration(labelText: 'Time limit'),
            items: [
              for (final m in [...jobTimeouts, ?extraT]) DropdownMenuItem(value: m, child: Text(m == 0 ? 'None' : minutesWords(m))),
            ],
            onChanged: (v) => setS(() => t = v ?? t)),
          const SizedBox(height: 8),
          DropdownButtonFormField<int>(
            initialValue: r, decoration: const InputDecoration(labelText: 'Retries after a failed run'),
            items: [for (final n in const [0, 1, 2, 3]) DropdownMenuItem(value: n, child: Text(n == 0 ? 'None' : n == 1 ? '1 try' : '$n tries'))],
            onChanged: (v) => setS(() => r = v ?? r)),
          if (r > 0) ...[
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              initialValue: w, decoration: const InputDecoration(labelText: 'Wait between tries'),
              items: [for (final m in jobRetryWaits) DropdownMenuItem(value: m, child: Text(minutesWords(m)))],
              onChanged: (v) => setS(() => w = v ?? w)),
          ],
          const SizedBox(height: 14),
          Row(children: [
            const Spacer(),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            const SizedBox(width: 8),
            FilledButton(onPressed: () => Navigator.pop(ctx, (t, r, r > 0 ? w : 5)), child: const Text('Next')),
          ]),
        ]),
      ),
    ));
  }

  /// The same choices as the web's Run form: every hour, every day at, every week on, or a systemd calendar time.
  Future<String?> _pickSchedule(String current) async {
    const days = {'Mon': 'Monday', 'Tue': 'Tuesday', 'Wed': 'Wednesday', 'Thu': 'Thursday', 'Fri': 'Friday', 'Sat': 'Saturday', 'Sun': 'Sunday'};
    final daily = RegExp(r'^\*-\*-\* (\d\d:\d\d):00$').firstMatch(current);
    final weekly = RegExp(r'^(Mon|Tue|Wed|Thu|Fri|Sat|Sun) \*-\*-\* (\d\d:\d\d):00$').firstMatch(current);
    var kind = current == '*-*-* *:00:00' ? 'hourly' : daily != null ? 'daily' : weekly != null ? 'weekly' : 'custom';
    var time = daily?.group(1) ?? weekly?.group(2) ?? '03:00', day = weekly?.group(1) ?? 'Mon';
    final custom = TextEditingController(text: current);
    String? bad;
    String value() => switch (kind) { 'hourly' => 'hourly', 'daily' => '*-*-* $time:00', 'weekly' => '$day *-*-* $time:00', _ => custom.text.trim() };
    final out = await showAppSheet<String>(context: context, showDragHandle: true, isScrollControlled: true, builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => Padding(
        padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('When it runs', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text('Times are the server\'s. A run that was missed while the server was off is made up when it starts.', style: TextStyle(color: ctx.c.muted, fontSize: 13)),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: kind, decoration: const InputDecoration(labelText: 'Runs'),
            items: const [
              DropdownMenuItem(value: 'hourly', child: Text('Every hour')),
              DropdownMenuItem(value: 'daily', child: Text('Every day at')),
              DropdownMenuItem(value: 'weekly', child: Text('Every week on')),
              DropdownMenuItem(value: 'custom', child: Text('A systemd calendar time')),
            ],
            onChanged: (v) => setS(() { kind = v ?? kind; bad = null; })),
          if (kind == 'weekly') ...[
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: day, decoration: const InputDecoration(labelText: 'Day'),
              items: [for (final e in days.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
              onChanged: (v) => setS(() => day = v ?? day)),
          ],
          if (kind == 'daily' || kind == 'weekly') ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.schedule_rounded, size: 18), label: Text('Time: $time'),
              onPressed: () async {
                final p = time.split(':');
                final t = await showTimePicker(context: ctx, initialTime: TimeOfDay(hour: int.parse(p[0]), minute: int.parse(p[1])),
                    builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true), child: child!));
                if (t != null) setS(() => time = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}');
              }),
          ],
          if (kind == 'custom') ...[
            const SizedBox(height: 8),
            TextField(onTapOutside: (_) => hideKeyboard(), textInputAction: TextInputAction.done, controller: custom, autocorrect: false,
                decoration: InputDecoration(labelText: 'Calendar time', hintText: 'Mon..Fri 18:00', errorText: bad,
                    helperText: 'Such as daily, Mon..Fri 18:00 or *-*-01 04:00. The server checks it.')),
          ],
          const SizedBox(height: 14),
          Row(children: [
            const Spacer(),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            const SizedBox(width: 8),
            FilledButton(onPressed: () {
              final v = value();
              if (!scheduleRe.hasMatch(v) || v == 'off') { setS(() => bad = 'Letters, digits, spaces and * : , . / ~ - only.'); return; }
              Navigator.pop(ctx, v);
            }, child: const Text('Next')),
          ]),
        ]),
      ),
    ));
    return out; // the field's controller goes with the sheet (it may still be on screen while the sheet closes)
  }

  Widget _spin(String what, IconData icon) =>
      busy == what ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : Icon(icon);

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
    final name = x?.name ?? r?.name ?? id.substring(0, 12);
    final running = x?.running ?? r?.running ?? false;
    final tone = x == null ? (r?.tone ?? 'muted') : ContainerRow(id: x.id, state: x.status, health: x.health, schedule: x.schedule).tone;
    final word = x == null ? (r?.word ?? '') : ContainerRow(id: x.id, state: x.status, health: x.health, schedule: x.schedule).word;
    final sc = x?.schedule ?? r?.schedule;                    // panel 7.9.27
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
              child: Notice(updateHint(x.update!.status, project: x.composeProject, canRecreate: widget.canRecreate, blocked: x.recreateBlocked.isNotEmpty), color: c.warn)),
          if (x != null && widget.canRecreate && x.composeProject.isEmpty && x.recreateBlocked.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12),   // panel 7.9.38
              child: Notice(x.recreateBlockedWords, color: c.muted)),
          if (x != null && widget.canRecreate && x.composeProject.isEmpty && x.recreateBlocked.isEmpty) Padding(padding: const EdgeInsets.only(top: 12),   // panel 7.9.28
              child: SizedBox(width: double.infinity, child: (x.update?.waiting ?? false)
                  ? FilledButton.icon(onPressed: busy != null ? null : _recreate, icon: _spin('recreate', Icons.system_update_alt_rounded), label: const Text('Recreate with the newer image'))
                  : OutlinedButton.icon(onPressed: busy != null ? null : _recreate, icon: _spin('recreate', Icons.autorenew_rounded), label: const Text('Recreate with the newest image')))),
          if (x != null && widget.hasVersions && (ver?.hasNewer ?? false)) ...[            // panel 7.9.107
            const SectionTitle('Newer versions'),
            NewerVersionsCard(v: ver!, enabled: busy == null, busyTag: busy == 'version' ? changingTo : null, onChange: _changeVersion),
          ],
          if (job != null) Padding(padding: const EdgeInsets.only(top: 12), child: Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              if (job!.running) const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              else Icon(job!.ok ? Icons.check_circle_rounded : Icons.error_rounded, color: job!.ok ? c.ok : c.bad, size: 18),
              const SizedBox(width: 8),
              Expanded(child: Text(job!.running ? '${job!.title}…' : job!.ok ? '${job!.title}: done.' : '${job!.title}: failed.',
                  style: TextStyle(color: c.ink, fontWeight: FontWeight.w700))),
            ]),
            if (!job!.running && !job!.ok && job!.error.isNotEmpty)
              Padding(padding: const EdgeInsets.only(top: 6), child: Text(job!.error, style: TextStyle(color: c.bad, fontSize: 12.5))),
            if (job!.logLines.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: SelectableText(
                (job!.logLines.length > 12 ? job!.logLines.sublist(job!.logLines.length - 12) : job!.logLines).join('\n'),
                style: TextStyle(color: c.muted, fontFamily: 'monospace', fontSize: 11.5, height: 1.35))),
          ]))),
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
                    label: Text(sc != null ? 'Run once now' : 'Start'))),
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
          if (sc != null) ...[                                         // panel 7.9.27: a job on a schedule
            const SectionTitle('Schedule'),
            Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _facts(context, [
                ('Runs', sc.words == sc.calendar ? sc.calendar : '${sc.words} (${sc.calendar})'),
                ('Now', sc.running ? 'doing its run' : 'waiting for its next run'),
                ('Next run', sc.next.isEmpty ? (sc.on ? 'not planned' : 'its timer is off') : sc.next),
                ('Last run', sc.lastWords.isEmpty ? 'not yet' : sc.lastWords),
                if (sc.timeout > 0 || sc.retries > 0 || widget.canLimits) ...[
                  ('Time limit', sc.timeoutWords),
                  ('Retries', sc.retriesWords),
                ],
                if (sc.retryAt.isNotEmpty && !sc.running) ('Next try', sc.retryAt),
              ]),
              if (sc.lastOk == false) Padding(padding: const EdgeInsets.only(top: 8), child: Text(
                  sc.timedOut
                      ? 'The last run took longer than its time limit of ${sc.timeoutWords}, so it was stopped.${sc.retryAt.isNotEmpty ? ' It will be tried again.' : ''}'
                      : 'The last run failed: its log below says why.${sc.retryAt.isNotEmpty ? ' It will be tried again.' : ''}',
                  style: TextStyle(color: c.warn, fontSize: 12.5))),
              if (widget.canSchedule && x?.schedule != null) Padding(padding: const EdgeInsets.only(top: 10), child: Row(children: [
                Expanded(child: OutlinedButton.icon(
                    onPressed: busy != null ? null : () => _schedule(end: false),
                    icon: busy == 'schedule' ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.edit_calendar_rounded),
                    label: const Text('Change'))),
                const SizedBox(width: 10),
                Expanded(child: OutlinedButton.icon(
                    onPressed: busy != null ? null : () => _schedule(end: true),
                    style: OutlinedButton.styleFrom(foregroundColor: c.bad),
                    icon: const Icon(Icons.event_busy_rounded), label: const Text('End schedule'))),
              ])),
              if (widget.canLimits && x?.schedule != null) Padding(padding: const EdgeInsets.only(top: 8), child: SizedBox(width: double.infinity, child: OutlinedButton.icon(
                  onPressed: busy != null ? null : _limits,
                  icon: _spin('limits', Icons.timer_outlined),
                  label: const Text('Time limit and retries')))),
            ])),
          ],
          if (x != null && x.schedule != null && widget.hasRuns) ...[   // panel 7.9.30: the web's Runs tab
            const SectionTitle('Runs'),
            ContainerRunsCard(key: ValueKey('$id ${x.schedule!.last} ${x.schedule!.running}'), client: widget.client, id: id, name: x.name, onRevoked: widget.onRevoked),
          ],
          if (x != null && widget.hasHistory) ...[                    // panel 7.9.27: the web's History tab
            const SectionTitle('History'),
            ContainerHistoryCard(key: ValueKey(id), client: widget.client, id: id, onRevoked: widget.onRevoked),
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
