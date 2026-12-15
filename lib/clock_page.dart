import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'backups.dart' show newIdempotencyKey;
import 'clock.dart';
import 'confirm.dart';
import 'safety.dart';
import 'ui.dart';

/// The server's clock (panel 6.66.0; app 0.47.0): synchronized or not, how far from the hardware clock, and the two fixes of
/// the Date & time page for operators and administrators on a full phone. Sign-in codes fail while the clock is wrong.
/// Since app 0.62.0 (panel 7.9.36): Time servers, chrony's servers with how each is doing, and for an administrator on a full
/// phone time servers of the panel's own beside the system's (when NTS, TCP port 4460, is blocked), or back to the system's own.
class ClockPage extends StatefulWidget {
  final PanelClient client;
  final String serverName;
  final bool canFix;
  final bool canServers; // time servers (panel 7.9.36, administrators on a full phone)
  final Guard guard;
  final Future<void> Function() onRevoked;
  const ClockPage({super.key, required this.client, required this.serverName, required this.canFix, this.canServers = false, required this.guard, required this.onRevoked});
  @override
  State<ClockPage> createState() => _ClockPageState();
}

class _ClockPageState extends State<ClockPage> {
  ClockHealth? h;
  String? error;
  String? done; // what the last fix did, in words
  String? busy; // the action running
  bool loading = true;
  final Map<String, String> _keys = {}; // action -> Idempotency-Key, kept for a retry of the same press

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final x = await widget.client.clock();
      if (mounted) setState(() { h = x; error = null; });
    } catch (e) {
      if (e is ApiError && e.unauthorised) {
        await widget.onRevoked();
        return;
      }
      if (mounted) setState(() => error = e is ApiError ? e.message : 'Could not load the clock.');
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> _fix(String action) async {
    final rtc = action == 'from-rtc';
    final ok = await confirmAction(context, widget.guard, ConfirmSpec(
      title: rtc ? 'Set the clock from the hardware clock?' : 'Restart network time?',
      action: rtc ? 'Set the clock' : 'Restart',
      authReason: rtc ? 'Set the clock of ${widget.serverName}' : 'Restart network time on ${widget.serverName}',
      destructive: rtc,
      needs: (c) => c.clockFix,
      impacts: rtc
          ? const [
              'The clock jumps to the hardware clock\'s time. This is usually right after a virtual machine was paused.',
              'If the hardware clock is wrong too, the clock gets worse: compare it with your phone first.',
              'The server refuses while network time has synchronized the clock.',
            ]
          : const [
              'The time service (chrony or systemd-timesyncd) restarts. With chrony, the clock is corrected at once when a time server answers.',
              'Nothing else is affected. It takes up to about 20 seconds.',
            ],
    ));
    if (!ok || !mounted) return;
    setState(() { busy = action; done = null; error = null; });
    final key = _keys[action] ??= newIdempotencyKey();
    try {
      final r = await widget.client.fixClock(action, key);
      _keys.remove(action);
      if (mounted) {
        setState(() {
          h = r.clock;
          done = r.clock.synced
              ? 'Done. The clock is synchronized.'
              : rtc ? 'Done. The clock was set from the hardware clock; network time will confirm it.' : 'Done. Network time restarted; it may take a few minutes to synchronize.';
        });
      }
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

  /// Time servers beside the system's own; [names] empty: back to the system's own.
  Future<void> _setServers(List<String> names) async {
    final back = names.isEmpty;
    final ok = await confirmAction(context, widget.guard, ConfirmSpec(
      title: back ? 'Back to the system\'s own time servers?' : 'Use ${names.join(', ')} too?',
      action: back ? 'Go back' : 'Use them',
      authReason: back ? 'Change the time servers of ${widget.serverName}' : 'Add time servers to ${widget.serverName}',
      needs: (c) => c.clockServers,
      impacts: back
          ? const [
              'The time servers the panel added are removed; the system\'s own stay as they were.',
              'If the system\'s own cannot be reached from this network, the clock stops being corrected.',
            ]
          : const [
              'They are used beside the system\'s own, with plain NTP (UDP port 123). The system\'s own lines are not changed.',
              'The server waits up to about 20 seconds for one to answer, then corrects the clock once.',
            ],
    ));
    if (!ok || !mounted) return;
    const action = 'servers';
    setState(() { busy = action; done = null; error = null; });
    final key = _keys['$action ${names.join(' ')}'] ??= newIdempotencyKey();
    try {
      final r = await widget.client.setClockServers(names, key);
      _keys.remove('$action ${names.join(' ')}');
      if (mounted) setState(() { h = r.clock; done = r.words; });
    } on ApiError catch (e) {
      if (e.status != 0) _keys.remove('$action ${names.join(' ')}');
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) setState(() => error = 'Could not reach the server.');
    } finally {
      if (mounted) setState(() => busy = null);
    }
  }

  Future<void> _chooseServers(ClockHealth x) async {
    final names = await showDialog<List<String>>(context: context, builder: (_) => _ServersDialog(initial: x.servers));
    if (names == null || !mounted) return;
    await _setServers(names);
  }

  Widget _servers(BuildContext context, ClockHealth x) {
    final c = context.c;
    Color tone(String t) => switch (t) { 'ok' => c.ok, 'warn' => c.warn, _ => c.muted };
    final can = widget.canServers && x.serversSettable;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SectionTitle('Time servers'),
      Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (x.chrony.isEmpty)
          Text(x.service == 'chrony' ? 'chrony lists no time servers.' : 'The time servers are listed with chrony only.', style: TextStyle(color: c.muted, fontSize: 13)),
        for (final s in x.chrony)
          Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: Row(children: [
            Icon(s.usable ? Icons.check_circle_rounded : s.state == '?' ? Icons.help_rounded : Icons.error_rounded, size: 16, color: tone(s.tone)),
            const SizedBox(width: 8),
            Expanded(child: Text(s.name, style: TextStyle(color: c.ink, fontSize: 13, fontWeight: s.inUse ? FontWeight.w700 : FontWeight.w400), overflow: TextOverflow.ellipsis)),
            const SizedBox(width: 8),
            Text(s.words, style: TextStyle(color: tone(s.tone), fontSize: 12.5)),
          ])),
        if (x.servers.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(
            'Added by the panel, beside the system\'s own: ${x.servers.join(', ')}', style: TextStyle(color: c.ink, fontSize: 13))),
      ])),
      if (x.noneReached && x.servers.isEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Notice(
          'None of the time servers is reached. Ubuntu\'s secure (NTS) time servers need TCP port 4460 out, which some networks block. '
          'Plain NTP servers such as pool.ntp.org (UDP port 123) usually work.${can ? '' : ' An administrator can add them here or under Date & time on the web.'}',
          color: c.warn)),
      if (can) ...[
        const SizedBox(height: 10),
        if (x.servers.isEmpty && x.noneReached) FilledButton.icon(
          onPressed: busy != null ? null : () => _setServers(const ['pool.ntp.org']),
          icon: busy == 'servers' ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.add_rounded),
          label: const Text('Add pool.ntp.org'),
        ),
        if (x.servers.isEmpty && !x.noneReached) OutlinedButton.icon(
          onPressed: busy != null ? null : () => _setServers(const ['pool.ntp.org']),
          icon: busy == 'servers' ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.add_rounded),
          label: const Text('Add pool.ntp.org'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: busy != null ? null : () => _chooseServers(x),
          icon: const Icon(Icons.edit_rounded),
          label: Text(x.servers.isEmpty ? 'Choose time servers' : 'Change time servers'),
        ),
        if (x.servers.isNotEmpty) TextButton(
          onPressed: busy != null ? null : () => _setServers(const []),
          child: const Text('Back to the system\'s own'),
        ),
      ],
    ]);
  }

  Color _tone(BuildContext context, ClockHealth x) {
    final c = context.c;
    return switch (x.tone) { 'ok' => c.ok, 'warn' => c.warn, _ => c.muted };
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
          PageHeading('Clock', subtitle: widget.serverName),
          if (error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(error!)),
          if (done != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(done!, color: c.ok)),
          if (loading && x == null) const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
          if (x != null) ...[
            Panel(child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              IconBadge(x.hasProblem ? Icons.update_disabled_rounded : Icons.schedule_rounded, _tone(context, x), size: 48),
              const SizedBox(width: 14),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Pill(x.word, _tone(context, x)),
                const SizedBox(height: 6),
                Text(x.headline, style: TextStyle(color: c.ink, fontSize: 16.5, fontWeight: FontWeight.w700)),
              ])),
            ])),
            if (x.available) Padding(padding: const EdgeInsets.only(top: 12), child: Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final f in <(String, String)>[
                ('Network time', x.ntp ? 'On' : 'Off'),
                if (x.service.isNotEmpty) ('Service', x.service),
                if (x.sourcesWords != null) ('Time servers', x.sourcesWords!),
                if (x.offsetWords != null) ('Hardware clock', x.offsetWords!),
                if (x.timezone.isNotEmpty) ('Time zone', x.timezone),
              ])
                Padding(padding: const EdgeInsets.only(top: 3), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(width: 120, child: Text(f.$1, style: TextStyle(color: c.muted, fontSize: 13))),
                  Expanded(child: Text(f.$2, style: TextStyle(color: c.ink, fontSize: 13))),
                ])),
            ]))),
            if (x.hint.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: Notice(x.hint, color: c.warn)),
            if (widget.canFix && x.available) ...[
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: busy != null ? null : () => _fix('resync'),
                icon: busy == 'resync' ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.sync_rounded),
                label: const Text('Restart network time'),
              ),
              if (x.fromRtcMakesSense) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: busy != null ? null : () => _fix('from-rtc'),
                  icon: busy == 'from-rtc' ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.memory_rounded),
                  label: const Text('Set the clock from the hardware clock'),
                ),
              ],
            ],
            if (x.available && (x.chrony.isNotEmpty || x.servers.isNotEmpty || (widget.canServers && x.serversSettable))) _servers(context, x),
            Padding(padding: const EdgeInsets.only(top: 14), child: Text(
              'Sign-in codes (two-step verification), certificates and update signatures depend on the time. The same as Date & time on the web panel.',
              style: TextStyle(color: c.muted, fontSize: 12.5))),
          ],
        ]),
      ),
    );
  }
}

/// Up to 5 time servers, separated by spaces or commas; empty: back to the system's own.
class _ServersDialog extends StatefulWidget {
  final List<String> initial;
  const _ServersDialog({required this.initial});
  @override
  State<_ServersDialog> createState() => _ServersDialogState();
}

class _ServersDialogState extends State<_ServersDialog> {
  late final TextEditingController t = TextEditingController(text: widget.initial.isEmpty ? 'pool.ntp.org' : widget.initial.join(', '));
  String? bad;

  @override
  void dispose() {
    t.dispose();
    super.dispose();
  }

  void _ok() {
    final names = parseTimeServers(t.text);
    if (names == null) {
      setState(() => bad = 'Up to 5 host names or addresses, such as pool.ntp.org, separated by spaces or commas.');
      return;
    }
    Navigator.pop(context, names);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Time servers'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Used beside the system\'s own, with plain NTP (UDP port 123). Leave it empty to go back to the system\'s own.'),
          const SizedBox(height: 12),
          TextField(onTapOutside: (_) => hideKeyboard(), textInputAction: TextInputAction.done,
            controller: t, autofocus: true, autocorrect: false, enableSuggestions: false, keyboardType: TextInputType.url,
            decoration: InputDecoration(hintText: 'pool.ntp.org, time.google.com', errorText: bad, errorMaxLines: 3),
            onSubmitted: (_) => _ok(),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: _ok, child: const Text('Next')),
        ],
      );
}
