import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'backups.dart' show newIdempotencyKey;
import 'clock.dart';
import 'confirm.dart';
import 'safety.dart';
import 'ui.dart';

/// The server's clock (panel 6.66.0; app 0.47.0): synchronized or not, how far from the hardware clock, and the two fixes of
/// the Date & time page for operators and administrators on a full phone. Sign-in codes fail while the clock is wrong.
class ClockPage extends StatefulWidget {
  final PanelClient client;
  final String serverName;
  final bool canFix;
  final Guard guard;
  final Future<void> Function() onRevoked;
  const ClockPage({super.key, required this.client, required this.serverName, required this.canFix, required this.guard, required this.onRevoked});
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
            Padding(padding: const EdgeInsets.only(top: 14), child: Text(
              'Sign-in codes (two-step verification), certificates and update signatures depend on the time. The same as Date & time on the web panel.',
              style: TextStyle(color: c.muted, fontSize: 12.5))),
          ],
        ]),
      ),
    );
  }
}
