import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'backups.dart' show newIdempotencyKey;
import 'cbackups.dart';
import 'confirm.dart';
import 'models.dart';
import 'safety.dart';
import 'ui.dart';

/// The backups of one container or stack (panel 6.95.0; app 0.54.0), opened from its screen. Back up now and Put back,
/// each followed as a job on the server; the schedule set on the web's Backups page is shown, not changed here. Deleting a
/// backup stays in the web panel. The panel checks the right again on every call: hiding a button is never the guard.
class ContainerBackupsPage extends StatefulWidget {
  final PanelClient client;
  final String serverName, kind, name;
  final Guard guard;
  final Future<void> Function() onRevoked;
  const ContainerBackupsPage({super.key, required this.client, required this.serverName, required this.kind, required this.name, required this.guard, required this.onRevoked});
  @override
  State<ContainerBackupsPage> createState() => _ContainerBackupsPageState();
}

class _ContainerBackupsPageState extends State<ContainerBackupsPage> {
  CBackupOverview? ov;
  CBackupJob? job;
  String? error, done, busy; // busy: 'run' or the file being put back
  bool loading = true, stop = true;
  Timer? _jobTimer;
  final Map<String, String> _keys = {}; // one key per press while its answer is unknown, so a retry never does it twice

  bool get _stack => widget.kind == 'stack';
  String get _what => _stack ? 'the stack ${widget.name}' : widget.name;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _jobTimer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final x = await widget.client.containerBackups(widget.kind, widget.name);
      if (mounted) setState(() { ov = x; error = null; if (busy == null) stop = x.schedule.stop; });
    } catch (e) {
      if (e is ApiError && e.unauthorised) { await widget.onRevoked(); return; }
      if (mounted) setState(() => error = e is ApiError ? (e.oldPanel ? 'This panel cannot do this from the phone. Update the panel to 6.95.0 or newer.' : e.message) : 'Could not load the backups.');
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> _start(String keyName, Future<String> Function(String key) call) async {
    setState(() { busy = keyName; error = null; done = null; job = null; });
    final key = _keys[keyName] ??= newIdempotencyKey();
    try {
      final id = await call(key);
      _keys.remove(keyName);
      _follow(id);
    } on ApiError catch (e) {
      if (e.status != 0) _keys.remove(keyName); // the server answered: a new press is a new action
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (mounted) setState(() { error = e.status == 0 ? '${e.message} Tap again to retry; it will not be done twice.' : e.message; busy = null; });
    } catch (_) {
      if (mounted) setState(() { error = 'Could not reach the server.'; busy = null; });
    }
  }

  Future<void> _follow(String id) async {
    _jobTimer?.cancel();
    try {
      final j = await widget.client.containerBackupJob(id);
      if (!mounted) return;
      setState(() => job = j);
      if (j.running) {
        _jobTimer = Timer(const Duration(seconds: 2), () => _follow(id));
        return;
      }
      setState(() {
        final wasRun = busy == 'run';
        busy = null;
        if (j.ok) done = wasRun ? 'Saved${j.size > 0 ? ', ${formatBytes(j.size)}' : ''}.' : 'Put back. What was there before was moved aside on the server (named ...before-restore-DATE): delete it there when all is well.';
      });
      await _load();
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (mounted) setState(() { error = e.message; busy = null; });
    } catch (_) {
      if (mounted) _jobTimer = Timer(const Duration(seconds: 4), () => _follow(id)); // it goes on on the server; ask again
    }
  }

  Future<void> _run() async {
    final ok = await confirmAction(context, widget.guard, ConfirmSpec(
      title: 'Back up $_what now?', action: 'Back up', authReason: 'Back up $_what on ${widget.serverName}',
      needs: (c) => c.containerBackups,
      impacts: [
        'Its folders and volumes (its data, not the image) are saved into the backup place set on the web\'s Backups page.',
        if (stop) '${_stack ? 'Its containers stop' : 'It stops'} while it is copied, so a database is saved in one piece, and ${_stack ? 'they start' : 'it starts'} again right after.'
        else 'It keeps running while it is copied: a database may be saved half way through a write.',
        'The newest ${ov?.schedule.keep ?? 10} backups are kept; an older one is deleted.',
      ],
    ));
    if (!ok || !mounted) return;
    await _start('run', (k) => widget.client.containerBackupRun(widget.kind, widget.name, stop, k));
  }

  Future<void> _restore(CBackup b) async {
    final g = widget.guard;
    final ok = await confirmAction(context, Guard(safety: g.safety, serverName: g.serverName, hostname: widget.name, fresh: g.fresh), ConfirmSpec(
      title: 'Put back the backup of ${_when(b.when)}?', action: 'Put back', destructive: true, typeToConfirm: true,
      authReason: 'Put back a backup of $_what on ${widget.serverName}', needs: (c) => c.containerBackups,
      impacts: [
        '${_stack ? 'Its containers stop' : 'It stops'}, its folders and volumes are replaced by the ones in this backup, then ${_stack ? 'they start' : 'it starts'} again.',
        'What is there now is moved aside (named ...before-restore-DATE), not deleted, so you can go back. If putting it back fails, everything is put back as it was.',
        'Whatever changed since ${_when(b.when)} is in the moved-aside copy only.',
        if (_stack) 'If its file changed since, deploy it again afterwards.',
      ],
    ));
    if (!ok || !mounted) return;
    await _start(b.file, (k) => widget.client.containerBackupRestore(b.file, widget.name, k));
  }

  String _when(int t) => formatWhen(DateTime.fromMillisecondsSinceEpoch(t * 1000));

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final o = ov;
    return Scaffold(
      appBar: plainBar(),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 28), children: [
          PageHeading('Backups', subtitle: _stack ? 'Stack ${widget.name}' : widget.name),
          if (error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(error!)),
          if (done != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(done!, color: c.ok)),
          if (loading && o == null) const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())),
          if (o != null) ...[
            if (!o.connected) Padding(padding: const EdgeInsets.only(bottom: 12),
                child: Notice('The backup place (a share or a disk) cannot be reached now. Check it on the web\'s Backups page.', color: c.warn)),
            Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('Its folders and volumes: its data, not the image.', style: TextStyle(color: c.muted, fontSize: 13.5)),
              SwitchListTile(contentPadding: EdgeInsets.zero, value: stop, onChanged: busy != null ? null : (v) => setState(() => stop = v),
                  title: Text(_stack ? 'Stop its containers while they are copied' : 'Stop it while it is copied'),
                  subtitle: const Text('A database is then saved in one piece.')),
              FilledButton.icon(
                onPressed: busy != null || !o.connected ? null : _run,
                icon: busy == 'run' ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.backup_rounded),
                label: const Text('Back up now')),
            ])),
            if (job != null) ...[
              const SectionTitle('Progress'),
              Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(job!.running ? 'Running…' : job!.ok ? 'Done' : 'Failed${job!.error.isEmpty ? '' : ': ${job!.error}'}',
                    style: TextStyle(color: job!.running ? c.brand : job!.ok ? c.ok : c.bad, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                for (final l in job!.lines.length > 8 ? job!.lines.sublist(job!.lines.length - 8) : job!.lines)
                  Text(l, style: TextStyle(color: c.muted, fontSize: 12, fontFamily: 'monospace')),
              ])),
            ],
            const SectionTitle('Schedule'),
            Panel(child: Text(
                !o.schedule.enabled ? 'Scheduled backups are off. Turn them on and choose what to back up on the web\'s Backups page.'
                    : o.schedule.chosen == false ? 'Scheduled backups are on (${o.schedule.words}), but this one is not chosen. Tick it on the web\'s Backups page.'
                    : '${o.schedule.words}. The newest ${o.schedule.keep} are kept.${o.failedWhy.isEmpty ? '' : '\nThe last one failed: ${o.failedWhy}'}',
                style: TextStyle(color: o.failedWhy.isNotEmpty ? c.bad : c.ink, fontSize: 13.5))),
            SectionTitle('Backups (${o.backups.length})'),
            if (o.backups.isEmpty) Panel(child: Text(o.connected ? 'No backup yet.' : 'Not known while the backup place cannot be reached.', style: TextStyle(color: c.muted))),
            if (o.backups.isNotEmpty) Panel(padding: const EdgeInsets.symmetric(vertical: 4), child: Column(children: [
              for (final b in o.backups) ListTile(
                leading: const Icon(Icons.inventory_2_outlined),
                title: Text(_when(b.when)),
                subtitle: Text(formatBytes(b.size)),
                trailing: TextButton(
                  onPressed: busy != null ? null : () => _restore(b),
                  child: busy == b.file ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Put back')),
              ),
            ])),
            Padding(padding: const EdgeInsets.only(top: 12), child: Text('Deleting a backup, and the schedule, are on the web\'s Backups page. Pull down to refresh.',
                style: TextStyle(color: c.muted, fontSize: 12.5))),
          ],
        ]),
      ),
    );
  }
}
