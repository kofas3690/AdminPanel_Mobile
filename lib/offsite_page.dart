import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'backups.dart' show newIdempotencyKey;
import 'confirm.dart';
import 'models.dart';
import 'offsite.dart';
import 'safety.dart';
import 'ui.dart';

/// The copy of the backups to another server (panel 7.0.0; app 0.55.0), opened from the Backups screen: where they go,
/// the last copies and their result, and Copy now, followed as a job on the server. Setting it up (the server, trusting
/// its key, the hour) stays in the web panel, where the fingerprint can be compared. The panel checks the right again on
/// every call: hiding the button is never the guard.
class OffsitePage extends StatefulWidget {
  final PanelClient client;
  final String serverName;
  final Guard guard;
  final Future<void> Function() onRevoked;
  const OffsitePage({super.key, required this.client, required this.serverName, required this.guard, required this.onRevoked});
  @override
  State<OffsitePage> createState() => _OffsitePageState();
}

class _OffsitePageState extends State<OffsitePage> {
  OffsiteOverview? ov;
  OffsiteJob? job;
  String? error, done;
  bool loading = true, busy = false;
  Timer? _jobTimer, _quiet;
  String? _key; // kept while the answer to Copy now is unknown, so a retry never starts two copies

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _jobTimer?.cancel();
    _quiet?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    _quiet?.cancel();
    try {
      final x = await widget.client.offsite();
      if (mounted) setState(() { ov = x; error = null; });
      // a copy started elsewhere (the web, the daily copy): look again in a while, until it ended
      if (x.running && !busy && mounted) _quiet = Timer(const Duration(seconds: 10), _load);
    } catch (e) {
      if (e is ApiError && e.unauthorised) { await widget.onRevoked(); return; }
      if (mounted) setState(() => error = e is ApiError ? (e.oldPanel ? 'This panel cannot show this on the phone. Update the panel to 7.0.0 or newer.' : e.message) : 'Could not load the copy to the other server.');
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> _run() async {
    final o = ov;
    if (o == null) return;
    final ok = await confirmAction(context, widget.guard, ConfirmSpec(
      title: 'Copy the backups now?', action: 'Copy now', authReason: 'Copy the backups of ${widget.serverName} to the other server',
      needs: (c) => c.offsite,
      impacts: [
        'The finished backups (the server\'s and the containers\') that are not there yet are sent to ${o.where}.',
        if (o.mirror) 'A copy there whose backup was removed here is removed there too (only files named like backups).',
        if (o.bwlimitKb > 0) 'At most ${o.bwlimitKb} KB/s, as set on the web\'s Backups page, so it can take a while.',
      ],
    ));
    if (!ok || !mounted) return;
    setState(() { busy = true; error = null; done = null; job = null; });
    final key = _key ??= newIdempotencyKey();
    try {
      final id = await widget.client.offsiteRun(key);
      _key = null;
      _follow(id);
    } on ApiError catch (e) {
      if (e.status != 0) _key = null; // the server answered: a new press is a new action
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (mounted) setState(() { error = e.status == 0 ? '${e.message} Tap again to retry; it will not be done twice.' : e.message; busy = false; });
      if (e.status == 409) await _load();
    } catch (_) {
      if (mounted) setState(() { error = 'Could not reach the server.'; busy = false; });
    }
  }

  Future<void> _follow(String id) async {
    _jobTimer?.cancel();
    try {
      final j = await widget.client.offsiteJob(id);
      if (!mounted) return;
      setState(() => job = j);
      if (j.running) {
        _jobTimer = Timer(const Duration(seconds: 2), () => _follow(id));
        return;
      }
      setState(() {
        busy = false;
        if (j.ok) done = j.result == null ? 'Copied.' : 'Copied: ${j.result!.words}.';
      });
      await _load();
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (mounted) setState(() { error = e.message; busy = false; });
    } catch (_) {
      if (mounted) _jobTimer = Timer(const Duration(seconds: 4), () => _follow(id)); // it goes on on the server; ask again
    }
  }

  String _when(int t) => formatWhen(DateTime.fromMillisecondsSinceEpoch(t * 1000));

  Widget _state(OffsiteOverview o) {
    final c = context.c;
    if (!o.setUp) {
      return Panel(child: Text(
          'Not set up yet. On the web panel\'s Backups page, under Copy to another server, set the server, let it accept this server\'s key and trust its key. Then the copies show here.',
          style: TextStyle(color: c.muted, fontSize: 13.5)));
    }
    final (String text, Color color, IconData icon) = o.running ? ('A copy runs now', c.brand, Icons.sync_rounded)
        : o.failing ? ('The last copy failed', c.bad, Icons.error_outline_rounded)
        : o.stale ? ('No good copy for 2 days', c.warn, Icons.warning_amber_rounded)
        : o.lastOk > 0 ? ('Copied', c.ok, Icons.cloud_done_outlined)
        : ('No copy yet', c.muted, Icons.cloud_outlined);
    return Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Icon(icon, color: color),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 16))),
      ]),
      if (o.failing && o.last!.error.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(o.last!.error, style: TextStyle(color: c.ink, fontSize: 13.5))),
      const SizedBox(height: 6),
      Text(o.lastOk > 0 ? 'Last good copy: ${_when(o.lastOk)}' : 'No good copy yet.', style: TextStyle(color: c.muted, fontSize: 13)),
      const SizedBox(height: 10),
      FilledButton.icon(
        onPressed: busy || o.running ? null : _run,
        icon: busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.cloud_upload_outlined),
        label: const Text('Copy now')),
    ]));
  }

  Widget _row(String k, String v, {bool mono = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 96, child: Text(k, style: TextStyle(color: context.c.muted, fontSize: 13))),
          Expanded(child: Text(v, style: TextStyle(color: context.c.ink, fontSize: 13.5, fontFamily: mono ? 'monospace' : null))),
        ]));

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final o = ov;
    return Scaffold(
      appBar: plainBar(),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 28), children: [
          PageHeading('Copy to another server', subtitle: widget.serverName),
          if (error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(error!)),
          if (done != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(done!, color: c.ok)),
          if (loading && o == null) const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())),
          if (o != null) ...[
            if (!o.rsync) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice('rsync is missing on this server. Reinstall the panel\'s package to put it back.', color: c.warn)),
            _state(o),
            if (job != null) ...[
              const SectionTitle('Progress'),
              Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(job!.running ? 'Copying…' : job!.ok ? 'Done' : 'Failed${job!.error.isEmpty ? '' : ': ${job!.error}'}',
                    style: TextStyle(color: job!.running ? c.brand : job!.ok ? c.ok : c.bad, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                for (final l in job!.lines.length > 8 ? job!.lines.sublist(job!.lines.length - 8) : job!.lines)
                  Text(l, style: TextStyle(color: c.muted, fontSize: 12, fontFamily: 'monospace')),
              ])),
            ],
            if (o.host.isNotEmpty) ...[
              const SectionTitle('Where to'),
              Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                _row('Server', o.where),
                _row('When', o.schedule),
                _row('Removed', o.mirror ? 'A copy there goes when its backup is removed here' : 'Copies there are kept'),
                if (o.bwlimitKb > 0) _row('Speed limit', '${o.bwlimitKb} KB/s'),
                _row('Its key', o.fingerprint.isEmpty ? 'Not trusted yet' : '${o.keyType} ${o.fingerprint}', mono: o.fingerprint.isNotEmpty),
              ])),
            ],
            SectionTitle('Last copies (${o.history.length})'),
            if (o.history.isEmpty) Panel(child: Text('No copy yet.', style: TextStyle(color: c.muted))),
            if (o.history.isNotEmpty) Panel(padding: const EdgeInsets.symmetric(vertical: 4), child: Column(children: [
              for (final h in o.history) ListTile(
                leading: Icon(h.ok ? Icons.check_circle_outline_rounded : Icons.error_outline_rounded, color: h.ok ? c.ok : c.bad),
                title: Text(_when(h.t)),
                subtitle: Text('${h.ok ? h.words : h.error.isEmpty ? 'Failed' : h.error}${h.who.isEmpty ? '' : '\nBy ${h.who}'}'),
                isThreeLine: true,
              ),
            ])),
            Padding(padding: const EdgeInsets.only(top: 12), child: Text('Setting it up, and turning the daily copy on or off, are on the web\'s Backups page. Pull down to refresh.',
                style: TextStyle(color: c.muted, fontSize: 12.5))),
          ],
        ]),
      ),
    );
  }
}
