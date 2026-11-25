import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'backups.dart' show newIdempotencyKey;
import 'confirm.dart';
import 'models.dart';
import 'packages.dart';
import 'safety.dart';
import 'ui.dart';

/// Software on the server (panel 6.47.0): search, and for an administrator on a full phone (after it was switched on in the web
/// panel) install or remove a package. Nothing is sent before the person has seen apt's own plan and confirmed it. One
/// Idempotency-Key per change, kept until it succeeds, so a retry never starts a second job. Progress is the shared software job.
class PackagesPage extends StatefulWidget {
  final PanelClient client;
  final String serverName;
  final bool canChange;
  final Guard guard;
  final Future<void> Function() onRevoked;
  const PackagesPage({super.key, required this.client, required this.serverName, required this.canChange, required this.guard, required this.onRevoked});
  @override
  State<PackagesPage> createState() => _PackagesPageState();
}

class _PackagesPageState extends State<PackagesPage> {
  final _q = TextEditingController();
  PackageSearch? found;
  String? error, searched;
  bool searching = false, busy = false;
  JobState? job;
  final List<String> log = [];
  int since = 0;
  Timer? poll;
  final Map<String, String> _keys = {}; // "install btop" -> its Idempotency-Key, until the change was accepted

  @override
  void initState() {
    super.initState();
    _attach();
  }

  @override
  void dispose() {
    poll?.cancel();
    _q.dispose();
    super.dispose();
  }

  Future<bool> _handle(Object e) async {
    if (e is ApiError && e.unauthorised) {
      poll?.cancel();
      await widget.onRevoked();
      return true;
    }
    return false;
  }

  /// If a software job is already running (from the web panel or the Updates screen), follow it.
  Future<void> _attach() async {
    try {
      final j = await widget.client.job();
      if (j.running && mounted) _follow(j.id);
    } catch (e) {
      await _handle(e);
    }
  }

  void _follow(String id) {
    poll?.cancel();
    since = 0;
    log.clear();
    setState(() => job = JobState(id, '', 'running', null, const [], 0));
    poll = Timer.periodic(const Duration(seconds: 2), (_) async {
      try {
        final j = await widget.client.job(id: id, since: since);
        if (!mounted) return;
        setState(() { log.addAll(j.lines); since = j.next; job = j; });
        if (j.finished) {
          poll?.cancel();
          if (searched != null) _search(again: true);
        }
      } catch (e) {
        if (await _handle(e)) return;
        if (mounted) setState(() => error = e is ApiError ? e.message : 'Lost contact with the server while following the job.');
      }
    });
  }

  Future<void> _search({bool again = false}) async {
    final q = again ? (searched ?? '') : _q.text.trim();
    if (!packageTermRe.hasMatch(q)) {
      setState(() => error = 'Search for 2 to 40 letters, digits, spaces or . + _ -');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() { searching = true; error = null; });
    try {
      final r = await widget.client.searchPackages(q);
      if (mounted) setState(() { found = r; searched = q; });
    } catch (e) {
      if (await _handle(e)) return;
      if (mounted) setState(() => error = e is ApiError ? e.message : 'Something unexpected went wrong while searching.');
    }
    if (mounted) setState(() => searching = false);
  }

  void _say(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _change(PackageHit p) async {
    final action = p.installed ? 'remove' : 'install';
    setState(() => busy = true);
    PackagePlan plan;
    try {
      plan = await widget.client.packagePlan(action, p.name);
    } catch (e) {
      if (await _handle(e)) return;
      if (mounted) {
        setState(() => busy = false);
        _say(e is ApiError ? e.message : 'Could not ask the server what this change would do.');
      }
      return;
    }
    if (!mounted) return;
    setState(() => busy = false);
    final remove = action == 'remove';
    final go = await confirmAction(context, widget.guard, ConfirmSpec(
      title: remove ? 'Remove ${p.name}?' : 'Install ${p.name}?',
      action: remove ? 'Remove' : 'Install',
      destructive: remove,
      typeToConfirm: remove || plan.remove.isNotEmpty,
      authReason: '${remove ? 'Remove' : 'Install'} ${p.name} on ${widget.guard.serverName}',
      needs: (c) => c.packagesChange,
      impacts: plan.impacts,
    ));
    if (!go || !mounted) return;
    final k = '$action ${p.name}';
    final key = _keys[k] ??= newIdempotencyKey();
    setState(() => busy = true);
    try {
      final id = await widget.client.runPackage(key, action, p.name);
      _keys.remove(k); // accepted: a new change gets a new key
      if (mounted) _follow(id);
    } catch (e) {
      if (await _handle(e)) return;
      if (mounted) _say(e is ApiError ? '${e.message} Tapping again will not start it twice.' : 'The change may not have been sent. Tapping again will not start it twice.');
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final running = job?.running ?? false;
    final f = found;
    return Scaffold(
      appBar: plainBar(),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 28), children: [
        PageHeading('Software', subtitle: widget.serverName),
        if (!widget.canChange)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Notice('Look only: this phone cannot install or remove software. An administrator can allow it in the web panel, on the Packages page; it then works on an administrator\'s full phone.', color: c.muted),
          ),
        Panel(child: Row(children: [
          Expanded(child: TextField(onTapOutside: (_) => hideKeyboard(),
            controller: _q,
            maxLength: 40,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _search(),
            decoration: const InputDecoration(hintText: 'Search, e.g. htop', counterText: '', prefixIcon: Icon(Icons.search_rounded)),
          )),
          const SizedBox(width: 8),
          FilledButton(onPressed: searching ? null : _search, child: const Text('Search')),
        ])),
        if (error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Notice(error!)),
        if (job != null && job!.id.isNotEmpty) ...[
          const SizedBox(height: 12),
          Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (running) const Padding(padding: EdgeInsets.only(bottom: 8), child: LinearProgressIndicator()),
            Text(running ? 'Working...' : job!.status == 'done' ? 'Finished' : 'Failed (code ${job!.returncode})',
                style: TextStyle(fontWeight: FontWeight.w600, color: job!.status == 'failed' ? c.bad : c.ink)),
            if (job!.kind.isNotEmpty) Text(job!.kind, style: TextStyle(color: c.muted, fontSize: 12.5)),
            Container(
              margin: const EdgeInsets.only(top: 8), padding: const EdgeInsets.all(10), height: 160, width: double.infinity,
              decoration: BoxDecoration(color: c.code, borderRadius: BorderRadius.circular(12)),
              child: SingleChildScrollView(reverse: true, child: SelectableText(log.join('\n'), style: TextStyle(fontFamily: 'monospace', fontSize: 11, color: c.ink))),
            ),
          ])),
        ],
        if (searching) const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
        if (!searching && f != null) ...[
          SectionTitle(f.results.isEmpty ? 'Nothing found for "$searched"' : 'Results for "$searched"${f.capped ? ' (first $packageMaxResults)' : ''}'),
          if (f.results.isNotEmpty)
            Panel(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Column(children: [
                for (var i = 0; i < f.results.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  _row(context, f.results[i], running),
                ],
              ]),
            ),
        ],
      ]),
    );
  }

  Widget _row(BuildContext context, PackageHit p, bool running) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text(p.name, style: TextStyle(color: c.ink, fontWeight: FontWeight.w700, fontSize: 15)),
            if (p.installed) Pill(p.version.isEmpty ? 'Installed' : 'Installed ${p.version}', c.ok),
          ]),
          if (p.summary.isNotEmpty)
            Padding(padding: const EdgeInsets.only(top: 2), child: Text(p.summary, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.muted, fontSize: 13))),
        ])),
        if (widget.canChange) ...[
          const SizedBox(width: 8),
          p.installed
              ? OutlinedButton(onPressed: busy || running ? null : () => _change(p), child: const Text('Remove'))
              : FilledButton.tonal(onPressed: busy || running ? null : () => _change(p), child: const Text('Install')),
        ],
      ]),
    );
  }
}
