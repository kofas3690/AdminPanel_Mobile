import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'backups.dart';
import 'confirm.dart';
import 'restore_page.dart';
import 'models.dart';
import 'offsite_page.dart';
import 'safety.dart';
import 'ui.dart';

/// Backups of one server: is it protected, what is running, what happened, and (for roles that may) back up now or
/// cancel. Rules this screen keeps: nothing is started without a confirmation; one Idempotency-Key per action, kept
/// while the answer is unknown so a retry can never start two backups; the buttons follow what the panel says
/// (`can_run`), never a guess; every load has a timeout (inside PanelClient) and an error fallback.
class BackupsPage extends StatefulWidget {
  final PanelClient client;
  final String serverName;
  final bool canRun; // the backup_run capability
  final bool canRestore; // the restore capability (panel 6.31.0): browse a copy and restore from it
  final bool canCheck; // backup_run, and a panel that has the check call (6.34.0): test that a copy can still be read
  final bool canDelete; // backup_delete, and a panel that has the delete call (6.35.0): delete one copy for good
  final bool canOffsite; // the offsite capability (panel 7.0.0): the copy to another server, its last copies and Copy now
  final Guard guard;
  final Future<void> Function() onRevoked; // the panel said 401
  final VoidCallback? onRequestApproval; // set when the panel makes backups approval-only for phones
  final Widget? topBar; // set when shown as the Backups tab: the server chip and bell row, with a large title instead of an app bar
  const BackupsPage({super.key, required this.client, required this.serverName, required this.canRun, this.canRestore = false, this.canCheck = false, this.canDelete = false, this.canOffsite = false, required this.guard, required this.onRevoked, this.onRequestApproval, this.topBar});
  @override
  State<BackupsPage> createState() => _BackupsPageState();
}

class _BackupsPageState extends State<BackupsPage> {
  BackupOverview? o;
  BackupHistory? hist;
  String? error; // why the data on screen may be old
  String? note; // result of the last action
  bool loading = true, acting = false, checking = false, _inflight = false;
  Timer? _timer;
  String? _runKey, _cancelKey; // kept until the panel gave a definite answer
  final Map<String, String> _checkKeys = {}; // one key per copy being checked, kept while the answer is unknown
  final Map<String, String> _deleteKeys = {}; // one key per copy being deleted, kept while the answer is unknown

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _schedule() {
    _timer?.cancel();
    if (!mounted) return;
    final secs = (o?.busy ?? false) ? 3 : 20; // follow a running backup closely, otherwise stay quiet
    _timer = Timer(Duration(seconds: secs), () => _load(quiet: true));
  }

  Future<void> _load({bool quiet = false}) async {
    if (_inflight) return;
    _inflight = true;
    if (!quiet && mounted) setState(() => loading = true);
    try {
      final ov = await widget.client.backups();
      BackupHistory? h = hist;
      try {
        h = await widget.client.backupHistory();
      } on ApiError catch (e) {
        if (e.unauthorised) rethrow; // the history is a bonus: keep the old list if only it fails
      }
      if (!mounted) return;
      setState(() { o = ov; hist = h; error = null; loading = false; });
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (!mounted) return;
      setState(() {
        error = e.status == 0 ? e.message : e.oldPanel ? 'This panel does not support backup management. Update the panel to 6.7.0 or newer.' : e.message;
        loading = false;
      });
    } catch (_) {
      if (mounted) setState(() { error = 'Something unexpected went wrong while loading backups.'; loading = false; });
    } finally {
      _inflight = false;
      _schedule();
    }
  }

  Future<void> _act({required bool start}) async {
    final ov = o;
    if (ov == null || acting) return;
    final dest = ov.config.destinationLabel.isEmpty ? 'the backup destination' : ov.config.destinationLabel;
    final yes = await confirmAction(context, widget.guard, start
        ? ConfirmSpec(
            title: 'Back up ${widget.serverName} now?', action: 'Back up now',
            authReason: 'Start a backup of ${widget.serverName}',
            needs: (c) => c.backupRun,
            impacts: [
              'Copies the chosen folders to $dest.',
              'It can take a while and uses some CPU and disk. Only one backup runs at a time.',
              if (ov.removesOldest) 'The oldest copy is removed afterwards (the newest ${ov.keep} are kept).',
              'The panel records who did this.',
            ])
        : ConfirmSpec(
            title: 'Cancel the running backup?', action: 'Cancel backup', destructive: true,
            authReason: 'Cancel the backup of ${widget.serverName}',
            needs: (c) => c.backupRun,
            impacts: const ['The unfinished file is removed.', 'Copies you already have are not touched, and the last result stays as it was.', 'The panel records who did this.']));
    if (!yes || !mounted) return;
    final key = start ? (_runKey ??= newIdempotencyKey()) : (_cancelKey ??= newIdempotencyKey());
    setState(() { acting = true; note = null; });
    String msg;
    try {
      if (start) { await widget.client.startBackup(key); } else { await widget.client.cancelBackup(key); }
      if (start) { _runKey = null; } else { _cancelKey = null; }
      msg = start ? 'Backup started.' : 'Backup cancelled.';
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (e.status == 0) {
        // The answer is unknown: keep the key, so tapping again repeats the SAME request and cannot start twice.
        msg = '${e.message} Tap again to retry; it will not start twice.';
      } else {
        if (start) { _runKey = null; } else { _cancelKey = null; }
        msg = e.message;
      }
    } catch (_) {
      msg = 'Something unexpected went wrong. Check the state below before trying again.';
    }
    if (!mounted) return;
    setState(() { acting = false; note = msg; });
    await _load(quiet: true);
  }

  /// Reads one copy through on the server (panel 6.34.0). Harmless, but it uses disk for a while, so it is confirmed like the rest.
  Future<void> _check(String name) async {
    if (checking || acting) return;
    final yes = await confirmAction(context, widget.guard, ConfirmSpec(
        title: 'Check this backup copy?', action: 'Check copy',
        authReason: 'Check a backup copy of ${widget.serverName}',
        needs: (c) => c.backupRun,
        impacts: const [
          'Reads the whole copy on the server to make sure it can still be restored.',
          'Nothing is changed and nothing is sent to the phone. A big copy can take a few minutes and uses some disk.',
          'The panel records who did this.',
        ]));
    if (!yes || !mounted) return;
    final key = _checkKeys[name] ??= newIdempotencyKey();
    setState(() { checking = true; note = 'Checking the copy. This can take a few minutes.'; });
    String msg;
    try {
      final res = await widget.client.checkBackup(name, key);
      _checkKeys.remove(name);
      msg = res.ok
          ? 'The copy is fine: ${res.entries ?? 0} items were read.'
          : 'This copy is damaged: ${res.error ?? 'it could not be read'}. Make a new backup, then delete the damaged copy${widget.canDelete ? '' : ' on the panel\'s Backups page'}.';
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (e.status == 0) {
        msg = '${e.message} Tap Check again to ask again; the same request is repeated.'; // the key is kept
      } else {
        _checkKeys.remove(name);
        msg = e.message;
      }
    } catch (_) {
      msg = 'Something unexpected went wrong. Look at the copy again before trying a second time.';
    }
    if (!mounted) return;
    setState(() { checking = false; note = msg; });
    await _load(quiet: true);
  }

  /// Deletes one copy for good (panel 6.35.0). The hostname must be typed, and the panel refuses the last copy.
  Future<void> _delete(String name) async {
    if (checking || acting) return;
    final yes = await confirmAction(context, widget.guard, ConfirmSpec(
        title: 'Delete this backup copy?', action: 'Delete copy', destructive: true, typeToConfirm: true,
        authReason: 'Delete a backup copy of ${widget.serverName}',
        needs: (c) => c.backupDelete,
        impacts: [
          'Copy: $name',
          'The copy is deleted for good. It cannot be undone.',
          'The last remaining copy and copies during a running backup are never deleted from the phone.',
          'The panel records who did this.',
        ]));
    if (!yes || !mounted) return;
    final key = _deleteKeys[name] ??= newIdempotencyKey();
    setState(() { acting = true; note = null; });
    String msg;
    try {
      final res = await widget.client.deleteBackup(name, key);
      _deleteKeys.remove(name);
      msg = 'Copy deleted. ${res.remaining} ${res.remaining == 1 ? 'copy is' : 'copies are'} left.';
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (e.status == 0) {
        msg = '${e.message} Tap Delete again to ask again; the same request is repeated and cannot delete twice.'; // the key is kept
      } else {
        _deleteKeys.remove(name);
        msg = e.message;
      }
    } catch (_) {
      msg = 'Something unexpected went wrong. Look at the copies again before trying a second time.';
    }
    if (!mounted) return;
    setState(() { acting = false; note = msg; });
    await _load(quiet: true);
  }

  Color _level(String l) {
    switch (l) {
      case 'ok': return context.c.ok;
      case 'warning': return context.c.warn;
      case 'critical': return context.c.bad;
      default: return context.c.muted;
    }
  }

  IconData _levelIcon(String l) {
    switch (l) {
      case 'ok': return Icons.verified_rounded;
      case 'warning': return Icons.warning_amber_rounded;
      case 'critical': return Icons.error_rounded;
      default: return Icons.pause_circle_outline_rounded;
    }
  }

  String _when(int t) => formatWhen(DateTime.fromMillisecondsSinceEpoch(t * 1000));

  Widget _health(BackupOverview v) {
    final col = _level(v.health.level);
    return Panel(child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      IconBadge(_levelIcon(v.health.level), col, size: 48),
      const SizedBox(width: 14),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(v.health.title, style: TextStyle(color: context.c.ink, fontSize: 17, fontWeight: FontWeight.w700)),
        if (v.health.detail.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(v.health.detail, style: TextStyle(color: context.c.muted, fontSize: 13.5))),
      ])),
    ]));
  }

  Widget _current(BackupOverview v) {
    final written = v.partialBytes;
    return Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text(v.running ? 'Backup running' : 'Backup starting', style: TextStyle(color: context.c.ink, fontSize: 16, fontWeight: FontWeight.w700))),
        Pill(v.running ? 'In progress' : 'Starting', context.c.brand),
      ]),
      const SizedBox(height: 12),
      const LinearProgressIndicator(), // no percentage: the panel cannot know the total in advance
      const SizedBox(height: 10),
      Text(
        [
          if (v.elapsedSeconds != null) 'Running for ${fmtDuration(v.elapsedSeconds)}',
          if (written != null && written > 0) '${formatBytes(written)} written so far',
        ].join('  -  ').ifEmpty('Waiting for the backup to begin...'),
        style: TextStyle(color: context.c.muted, fontSize: 13.5),
      ),
      if (widget.canRun && v.running) Padding(
        padding: const EdgeInsets.only(top: 12),
        child: OutlinedButton.icon(
          onPressed: acting ? null : () => _act(start: false),
          icon: const Icon(Icons.stop_circle_outlined),
          label: const Text('Cancel backup'),
        ),
      ),
    ]));
  }

  Widget _runButton(BackupOverview v) {
    if (!widget.canRun) {
      if (widget.onRequestApproval != null) {
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: double.infinity, child: FilledButton.tonalIcon(onPressed: widget.onRequestApproval, icon: const Icon(Icons.how_to_reg_rounded), label: const Text('Ask for approval to back up'))),
          Padding(padding: const EdgeInsets.only(top: 6), child: Text('Backups from the phone need a second administrator to approve.', style: TextStyle(color: context.c.muted, fontSize: 13))),
        ]);
      }
      return Text('Your role cannot start backups from the phone.', style: TextStyle(color: context.c.muted, fontSize: 13));
    }
    final enabled = v.canRun && !acting && !checking;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(width: double.infinity, child: FilledButton.icon(
        onPressed: enabled ? () => _act(start: true) : null,
        icon: acting ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.backup_rounded),
        label: const Text('Back up now'),
      )),
      if (!v.canRun && v.blockedReason != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(v.blockedReason!, style: TextStyle(color: context.c.muted, fontSize: 13))),
    ]);
  }

  Widget _runRow(BackupRun r) {
    final col = r.cancelled ? context.c.muted : r.ok ? context.c.ok : context.c.bad;
    final bits = [
      _when(r.t),
      if (r.ok && r.size != null) formatBytes(r.size!),
      if (r.seconds != null) fmtDuration(r.seconds),
    ];
    return ListTile(
      dense: true,
      onTap: () => _showRun(r),
      leading: Icon(r.cancelled ? Icons.cancel_outlined : r.ok ? Icons.check_circle_rounded : Icons.error_rounded, color: col),
      title: Text(r.outcome, style: TextStyle(color: context.c.ink, fontWeight: FontWeight.w600)),
      subtitle: Text(bits.join('  -  '), style: TextStyle(color: context.c.muted)),
      trailing: r.ok && !r.available
          ? Pill('removed', context.c.muted)
          : r.ok && r.available && r.checked != null && !r.checked!.ok ? Pill('damaged', context.c.bad) : null,
    );
  }

  void _openRestore(String copy) => Navigator.push(context, MaterialPageRoute(builder: (_) => RestorePage(
      client: widget.client, serverName: widget.serverName, copy: copy, guard: widget.guard, onRevoked: widget.onRevoked)));

  void _openRestored() => Navigator.push(context, MaterialPageRoute(builder: (_) => RestoredFoldersPage(
      client: widget.client, serverName: widget.serverName, guard: widget.guard, onRevoked: widget.onRevoked)));

  void _showRun(BackupRun r) {
    Widget row(String k, String? v) => v == null ? const SizedBox.shrink() : Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 104, child: Text(k, style: TextStyle(color: context.c.muted))),
        Expanded(child: SelectableText(v, style: TextStyle(color: context.c.ink))),
      ]),
    );
    showAppSheet<void>(context: context, showDragHandle: true, isScrollControlled: true, builder: (_) => SafeArea(child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Backup ${r.outcome.toLowerCase()}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        row('Finished', '${_when(r.t)} (${formatAge(r.ageSeconds)})'),
        row('Started', r.started == null ? null : _when(r.started!)),
        row('Took', r.seconds == null ? null : fmtDuration(r.seconds)),
        row('Copy', r.name),
        row('Size', r.size == null ? null : formatBytes(r.size!)),
        row('Still there', r.name == null ? null : r.available ? 'Yes' : 'No, it was removed'),
        row('Last check', r.name == null || !r.available ? null : r.checked == null ? 'Never checked' : '${r.checked!.ok ? 'Fine' : 'DAMAGED'}, ${_when(r.checked!.t)}'),
        row('Destination', r.destination),
        row('Old copies removed', r.pruned == null ? null : '${r.pruned}'),
        row('Problem', r.error),
        row('Warning', r.warning),
        if (widget.canCheck && r.ok && r.available && r.name != null) Padding(
          padding: const EdgeInsets.only(top: 16),
          child: SizedBox(width: double.infinity, child: FilledButton.tonalIcon(
            onPressed: checking ? null : () { Navigator.pop(context); _check(r.name!); },
            icon: const Icon(Icons.verified_outlined),
            label: const Text('Check this copy'),
          )),
        ),
        if (widget.canDelete && r.ok && r.available && r.name != null) Padding(
          padding: const EdgeInsets.only(top: 16),
          child: SizedBox(width: double.infinity, child: OutlinedButton.icon(
            onPressed: (checking || acting) ? null : () { Navigator.pop(context); _delete(r.name!); },
            style: OutlinedButton.styleFrom(foregroundColor: context.c.bad),
            icon: const Icon(Icons.delete_outline_rounded),
            label: const Text('Delete this copy'),
          )),
        ),
        if (widget.canRestore && r.ok && r.available && r.name != null) Padding(
          padding: const EdgeInsets.only(top: 16),
          child: SizedBox(width: double.infinity, child: FilledButton.tonalIcon(
            onPressed: () { Navigator.pop(context); _openRestore(r.name!); },
            icon: const Icon(Icons.settings_backup_restore_rounded),
            label: const Text('Browse and restore'),
          )),
        ),
      ]),
    )));
  }

  Widget _summary(BackupOverview v) {
    final used = v.diskTotal != null && v.diskTotal! > 0 && v.diskFree != null ? 1 - v.diskFree! / v.diskTotal! : null;
    return Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _kv('Last good backup', v.lastSuccess == null ? 'None yet' : '${formatAge(v.lastSuccess!.ageSeconds)}  (${_when(v.lastSuccess!.t)})'),
      if (v.lastSuccess?.size != null) _kv('Its size', formatBytes(v.lastSuccess!.size!)),
      if (v.last != null && !v.last!.ok) _kv(v.last!.cancelled ? 'Last attempt' : 'Last attempt failed', '${formatAge(v.last!.ageSeconds)}${v.last!.error == null ? '' : ': ${v.last!.error}'}'),
      _kv('Copies kept', v.copiesCount == 0 ? 'None' : '${v.copiesCount} (${formatBytes(v.copiesBytes)})'),
      if (v.keep > 0) _kv('Keeps the newest', '${v.keep}${v.removesOldest ? ' - the next backup removes the oldest' : ''}'),
      _kv('Destination', v.config.destinationLabel.isEmpty ? 'Unknown' : '${v.config.destinationLabel}${v.config.destinationReady ? '' : ' (not connected)'}'),
      _kv('Schedule', scheduleText(v.config.schedule, v.config.hour)),
      if (v.diskFree != null) _kv('Free on destination', formatBytes(v.diskFree!)),
      if (used != null) Padding(padding: const EdgeInsets.only(top: 8), child: LinearProgressIndicator(value: used.clamp(0.0, 1.0).toDouble(), minHeight: 6, borderRadius: BorderRadius.circular(3))),
    ]));
  }

  /// A section of the page: its title and its card, kept together so they can sit two by two on a tablet (0.76.0).
  Widget _section(String title, Widget card) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [SectionTitle(title), card]);

  Widget _kv(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 130, child: Text(k, style: TextStyle(color: context.c.muted, fontSize: 13.5))),
          Expanded(child: Text(v, style: TextStyle(color: context.c.ink, fontSize: 14, fontWeight: FontWeight.w600))),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final v = o;
    final embedded = widget.topBar != null;
    return Scaffold(
      appBar: embedded ? null : AppBar(title: Text('Backups - ${widget.serverName}', overflow: TextOverflow.ellipsis)),
      body: RefreshIndicator(
        onRefresh: () => _load(),
        child: ListView(padding: EdgeInsets.fromLTRB(embedded ? 0 : 16, embedded ? 0 : 8, embedded ? 0 : 16, 28 + navRoom(context)), children: [
          if (embedded) TabHeader(topBar: widget.topBar!, title: 'Backups', subtitle: widget.serverName),
          Padding(padding: EdgeInsets.symmetric(horizontal: embedded ? 16 : 0), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(v == null ? error! : 'Could not refresh: $error\nWhat you see may be out of date.')),
          if (note != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(note!, color: context.c.brand)),
          if (v == null && loading) const Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator())),
          if (v != null) ...[
            _health(v),
            const SizedBox(height: 12),
            if (v.busy) ...[_current(v), const SizedBox(height: 12)],
            _runButton(v),
            // 0.76.0: on a tablet these sections go two by two; the history stays full width below
            TwoUp(children: [
              _section('Overview', _summary(v)),
              if (widget.canOffsite)
                _section('Copy to another server', Panel(padding: const EdgeInsets.symmetric(vertical: 4), child: ListTile(
                  leading: const Icon(Icons.cloud_upload_outlined),
                  title: const Text('Copy to another server'),
                  subtitle: const Text('The last copies, and Copy now'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => OffsitePage(
                      client: widget.client, serverName: widget.serverName, guard: widget.guard, onRevoked: widget.onRevoked))),
                ))),
              if (v.config.sources.isNotEmpty)
                _section('What is backed up', Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  for (final s in v.config.sources) Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Text(s, style: TextStyle(color: context.c.ink, fontSize: 13.5, fontFamily: 'monospace'))),
                ]))),
              if (v.config.hasLeftOut) _section('Left out of backups', BackupLeftOutCard(config: v.config)),
              if (v.trend.length >= 2) _section('Backup size', BackupSizeCard(trend: v.trend, growth: v.growth)),
              if (widget.canRestore)
                _section('Restore', Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Tap a good backup in the history, then Browse and restore. A restore only copies files into a protected folder on the server.', style: TextStyle(color: context.c.muted, fontSize: 13.5)),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(onPressed: _openRestored, icon: const Icon(Icons.folder_special_outlined), label: const Text('Restored folders')),
                ]))),
            ]),
            const SectionTitle('History'),
            if (hist == null || hist!.items.isEmpty)
              Panel(child: Text('No backups recorded yet.', style: TextStyle(color: context.c.muted)))
            else
              Panel(padding: const EdgeInsets.symmetric(vertical: 4), child: Column(children: [
                for (var i = 0; i < hist!.items.length; i++) ...[
                  if (i > 0) const Divider(),
                  _runRow(hist!.items[i]),
                ],
              ])),
          ],
          ])),
        ]),
      ),
    );
  }
}

/// What every backup skips, and the folders the administrator chose to skip in the web panel (read only).
class BackupLeftOutCard extends StatelessWidget {
  final BackupConfig config;
  const BackupLeftOutCard({super.key, required this.config});
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (config.leftOutStandard.isNotEmpty) ...[
        Text('Always left out (tools and caches that are downloaded again)', style: TextStyle(color: c.muted, fontSize: 12.5)),
        const SizedBox(height: 4),
        Text(config.leftOutStandard.join(', '), style: TextStyle(color: c.ink, fontSize: 13.5, fontFamily: 'monospace')),
      ],
      if (config.leftOutChosen.isNotEmpty) ...[
        if (config.leftOutStandard.isNotEmpty) const SizedBox(height: 10),
        Text('Chosen on the web panel', style: TextStyle(color: c.muted, fontSize: 12.5)),
        const SizedBox(height: 4),
        for (final s in config.leftOutChosen) Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Text(s, style: TextStyle(color: c.ink, fontSize: 13.5, fontFamily: 'monospace'))),
      ],
    ]));
  }
}

/// The sizes of the last successful copies as small bars, and a plain warning when the newest is much bigger than usual.
class BackupSizeCard extends StatelessWidget {
  final List<SizePoint> trend;
  final SizeGrowth? growth;
  const BackupSizeCard({super.key, required this.trend, this.growth});
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final biggest = trend.fold<int>(1, (a, p) => p.size > a ? p.size : a);
    final jumped = growth?.jumped ?? false;
    return Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (jumped) Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(
          'The newest backup (${formatBytes(growth!.newest)}) is ${growth!.ratio == null ? 'much' : '${growth!.ratio!.toStringAsFixed(1)} times'} bigger than usual (about ${formatBytes(growth!.typical)}). '
          'Something large may have been added. On the web panel, Backups, "What makes a backup big" shows where.',
          style: TextStyle(color: c.warn, fontSize: 13.5, fontWeight: FontWeight.w700)),
      ),
      SizedBox(
        height: 64,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (var i = 0; i < trend.length; i++) Expanded(child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: FractionallySizedBox(
              heightFactor: (trend[i].size / biggest).clamp(0.04, 1.0).toDouble(),
              alignment: Alignment.bottomCenter,
              child: DecoratedBox(decoration: BoxDecoration(color: jumped && i == trend.length - 1 ? c.warn : c.brand, borderRadius: BorderRadius.circular(4))),
            ),
          )),
        ]),
      ),
      const SizedBox(height: 8),
      Text('Last ${trend.length} backups: ${formatBytes(trend.first.size)} to ${formatBytes(trend.last.size)}', style: TextStyle(color: c.muted, fontSize: 12.5)),
    ]));
  }
}

extension _Fallback on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}
