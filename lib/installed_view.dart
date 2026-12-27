import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'api.dart';
import 'backups.dart' show newIdempotencyKey;
import 'confirm.dart';
import 'containers_page.dart' show ContainerLogo;
import 'installed.dart';
import 'safety.dart';
import 'ui.dart';

/// The app store's Installed tab (panel 7.9.108; app 0.76.24): every container as the store shows it, apps first and then
/// each stack's, with its state, Open buttons and an update or newer version. Tapping one opens its container page.
class InstalledView extends StatefulWidget {
  final PanelClient client;
  final void Function(String id) openContainer;
  final Future<void> Function() onRevoked;
  final InstalledApps? initial; // tests
  final bool logos; // tests: no logo downloads
  // 0.76.25 (panel 7.9.109): Update all, for administrators on a full phone; null without it
  final Guard? guard;
  final UpdateAllRun? initialRun; // tests
  const InstalledView({super.key, required this.client, required this.openContainer, required this.onRevoked, this.initial, this.logos = true,
      this.guard, this.initialRun});
  @override
  State<InstalledView> createState() => _InstalledViewState();
}

/// "It is not running." -> "it is not running", to sit inside a sentence.
String _quiet(String why) {
  final w = why.endsWith('.') ? why.substring(0, why.length - 1) : why;
  return w.isEmpty ? w : w[0].toLowerCase() + w.substring(1);
}

class _InstalledViewState extends State<InstalledView> {
  InstalledApps? data;
  String? error;
  bool loading = true;
  String q = '', show = '';
  // Update all (0.76.25)
  UpdateAllRun? run;
  bool planning = false;
  String? runError;
  String? _key; // the Idempotency-Key of the start being sent, kept until the panel answered
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    data = widget.initial;
    run = widget.initialRun;
    if (data == null) { _load(); } else { loading = false; }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _updateAll() async {
    final g = widget.guard;
    if (g == null || planning) return;
    setState(() { planning = true; runError = null; });
    UpdatePlan p;
    try {
      p = await widget.client.updateAllPlan();
    } catch (e) {
      if (e is ApiError && e.unauthorised) { await widget.onRevoked(); return; }
      if (mounted) setState(() { planning = false; runError = e is ApiError ? e.message : 'Could not reach the server.'; });
      return;
    }
    if (!mounted) return;
    setState(() => planning = false);
    if (p.job.isNotEmpty) { _follow(p.job); return; }
    if (p.apps.isEmpty) {
      setState(() => runError = ['Nothing can be updated here now.', for (final x in p.skipped) '${x.title}: ${x.why}'].join('\n'));
      return;
    }
    final one = p.apps.length == 1;
    final ok = await confirmAction(context, g, ConfirmSpec(
      title: one ? 'Update ${p.apps.single.title}?' : 'Update ${p.apps.length} apps?',
      action: 'Update all',
      authReason: 'Update ${p.apps.length} app${one ? '' : 's'} on ${g.serverName}',
      needs: (c) => c.containerRecreate,
      impacts: [
        for (final x in p.apps) '${x.title}: ${x.why}.',
        one ? 'It is made again with the same settings and watched. If it does not stay up, it is put back as it was.'
            : 'One at a time: each is made again with the same settings and watched. If one does not stay up, it is put back as it was and the others still go ahead.',
        'Data in volumes and folders stays.',
        if (p.skipped.isNotEmpty) 'Left out: ${p.skipped.map((x) => x.why.isEmpty ? x.title : '${x.title} (${_quiet(x.why)})').join('; ')}.',
      ],
    ));
    if (!ok || !mounted) return;
    final key = _key ??= newIdempotencyKey();
    try {
      final j = await widget.client.updateAllStart([for (final x in p.apps) x.key], key);
      _key = null;
      _follow(j);
    } on ApiError catch (e) {
      if (e.status != 0) _key = null;
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (mounted) setState(() => runError = e.message);
    } catch (_) {
      if (mounted) setState(() => runError = 'Could not reach the server.');
    }
  }

  void _follow(String id) {
    _timer?.cancel();
    Future<void> tick() async {
      try {
        final r = await widget.client.updateAllRun(id);
        if (!mounted) return;
        setState(() { run = r; runError = null; });
        if (r.running) { _timer = Timer(const Duration(seconds: 2), tick); } else { _load(); }
      } catch (e) {
        if (e is ApiError && e.unauthorised) { await widget.onRevoked(); return; }
        if (mounted) setState(() => runError = e is ApiError ? e.message : 'Could not reach the server.');
        if (mounted) _timer = Timer(const Duration(seconds: 4), tick);
      }
    }
    tick();
  }

  Widget _runPanel(BuildContext context, UpdateAllRun r) {
    final c = context.c;
    final head = r.running ? (r.of > 0 ? 'Updating ${r.step} of ${r.of}: ${r.now}…' : '${r.title}…')
        : r.ok ? '${r.title}: done.' : '${r.title}: ${r.updated} of ${r.steps.length} updated.';
    return Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        if (r.running) const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
        else Icon(r.ok ? Icons.check_circle_rounded : Icons.error_rounded, color: r.ok ? c.ok : c.bad, size: 18),
        const SizedBox(width: 8),
        Expanded(child: Text(head, style: TextStyle(color: c.ink, fontWeight: FontWeight.w700))),
      ]),
      for (final s in r.steps) Padding(padding: const EdgeInsets.only(top: 6), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(s.ok ? Icons.check_rounded : s.rolledBack ? Icons.undo_rounded : Icons.close_rounded, size: 16, color: s.ok ? c.ok : c.bad),
        const SizedBox(width: 6),
        Expanded(child: Text(s.ok ? '${s.title}: updated${s.how == 'version' ? ' to ${s.tag}' : ''}.'
            : '${s.title}: ${s.rolledBack ? 'put back as it was' : 'not updated'}. ${s.error}',
            style: TextStyle(color: s.ok ? c.ink : c.bad, fontSize: 13))),
      ])),
    ]));
  }

  Future<void> _load() async {
    if (mounted) setState(() => loading = true);
    try {
      final x = await widget.client.storeInstalled();
      if (mounted) setState(() { data = x; error = null; });
    } catch (e) {
      if (e is ApiError && e.unauthorised) { await widget.onRevoked(); return; }
      if (mounted) setState(() => error = e is ApiError ? e.message : 'Could not load what is installed.');
    }
    if (mounted) setState(() => loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final x = data;
    if (x == null) {
      return Column(children: [
        if (error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(error!)),
        if (loading) const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
        else OutlinedButton.icon(onPressed: _load, icon: const Icon(Icons.refresh_rounded), label: const Text('Try again')),
      ]);
    }
    final rows = x.filter(q, show: show);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(error!)),
      if (!x.running) Notice(x.error.isEmpty ? 'Docker is not running.' : x.error, color: c.warn)
      else if (x.apps.isEmpty) Padding(padding: const EdgeInsets.all(24), child: Center(child: Text(
          'Nothing is installed yet. Find an app in the other tabs.', textAlign: TextAlign.center, style: TextStyle(color: c.muted))))
      else ...[
        if (run != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: _runPanel(context, run!)),
        if (runError != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(runError!)),
        if (widget.guard != null && x.updates > 0 && !(run?.running ?? false)) Padding(padding: const EdgeInsets.only(bottom: 12), child: Panel(
          child: Row(children: [
            Expanded(child: Text(x.updates == 1 ? '1 app has an update.' : '${x.updates} apps have an update.',
                style: TextStyle(color: c.ink, fontWeight: FontWeight.w700))),
            FilledButton.icon(onPressed: planning ? null : _updateAll, icon: const Icon(Icons.system_update_alt_rounded), label: const Text('Update all')),
          ]),
        )),
        TextField(
          onTapOutside: (_) => hideKeyboard(), textInputAction: TextInputAction.search,
          decoration: const InputDecoration(hintText: 'Search what is installed', prefixIcon: Icon(Icons.search_rounded)),
          onChanged: (v) => setState(() => q = v),
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 6, children: [
          for (final (k, w) in [('', 'All ${x.apps.length}'), ('running', 'Running ${x.runningCount}'), ('stopped', 'Stopped ${x.apps.length - x.runningCount}'),
              ('updates', 'With an update ${x.updates}')])
            ChoiceChip(label: Text(w), selected: show == k, showCheckmark: false, onSelected: (_) => setState(() => show = k)),
        ]),
        if (rows.isEmpty) Padding(padding: const EdgeInsets.all(24), child: Center(child: Text('No installed app matches.', style: TextStyle(color: c.muted)))),
        for (final g in x.groups) if (rows.any((a) => a.stack == g)) ...[
          SectionTitle(g.isEmpty ? 'Apps' : 'Stack: $g'),
          Panel(padding: const EdgeInsets.symmetric(vertical: 4), child: Column(children: [
            for (final (i, a) in rows.where((a) => a.stack == g).indexed) ...[
              if (i > 0) const Divider(height: 1, indent: 68),
              _row(context, a),
            ],
          ])),
        ],
        Padding(padding: const EdgeInsets.only(top: 14), child: Text(
            'Tap an app for its page: logs, settings, Recreate, Change version and Remove. Newer versions show here once the Containers page has looked for them.',
            style: TextStyle(color: c.muted, fontSize: 12.5))),
      ],
    ]);
  }

  Widget _row(BuildContext context, InstalledApp a) {
    final c = context.c;
    final stateColor = !a.running ? c.muted : a.unhealthy ? c.warn : c.ok;
    return InkWell(
      onTap: () => widget.openContainer(a.id),
      child: Padding(padding: const EdgeInsets.fromLTRB(16, 10, 12, 10), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        widget.logos ? ContainerLogo(client: widget.client, name: a.icon.isEmpty ? null : a.icon, color: c.brand)
            : IconBadge(Icons.view_in_ar_rounded, c.brand),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(a.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.ink, fontWeight: FontWeight.w700, fontSize: 15)),
          Text('${a.from} · ${a.name} · ${a.image}', maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.muted, fontSize: 12.5)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Pill(a.stateWords, stateColor),
            if (a.newest.isNotEmpty) Pill('New version ${a.newest}', c.warn)
            else if (a.update == 'update') Pill('Update available', c.warn),
            for (final l in a.open.take(2))
              ActionChip(label: Text(l.label), visualDensity: VisualDensity.compact,
                  onPressed: () => launchUrl(l.uri(widget.client.host), mode: LaunchMode.externalApplication)),
          ]),
        ])),
        Icon(Icons.chevron_right_rounded, color: c.muted),
      ])),
    );
  }
}
