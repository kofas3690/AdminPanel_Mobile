import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'approvals.dart' show approvalActionWord;
import 'backups.dart' show newIdempotencyKey;
import 'confirm.dart';
import 'power.dart';
import 'safety.dart';
import 'ui.dart';

/// Restart and shut down (panel 6.93.0; app 0.53.0). An administrator's full phone does it at once when the web panel allows
/// it (Scheduled reboot page, Phone), after typing the server's own name. Otherwise the phone asks for it, and a different
/// administrator approves (Approvals). The panel checks every right again on every call: hiding a button is never the guard.
class PowerPage extends StatefulWidget {
  final PanelClient client;
  final String serverName;
  final Guard guard;
  final Future<void> Function() onRevoked;
  final void Function(String action)? onAskApproval; // opens Approvals with this request; null when this phone cannot ask
  const PowerPage({super.key, required this.client, required this.serverName, required this.guard, required this.onRevoked, this.onAskApproval});
  @override
  State<PowerPage> createState() => _PowerPageState();
}

class _PowerPageState extends State<PowerPage> {
  PowerState? st;
  String? error, done;
  bool loading = true, acting = false;
  final Map<String, String> _keys = {}; // one key per action while its answer is unknown, so a retry never does it twice

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final x = await widget.client.power();
      if (mounted) setState(() { st = x; error = null; });
    } catch (e) {
      if (e is ApiError && e.unauthorised) { await widget.onRevoked(); return; }
      if (mounted) setState(() => error = e is ApiError ? (e.oldPanel ? 'This panel cannot do this from the phone. Update the panel to 6.93.0 or newer.' : e.message) : 'Could not load this.');
    }
    if (mounted) setState(() => loading = false);
  }

  /// The confirmation types the name the panel reports now, not the one the dashboard saw earlier.
  Guard _guardFor(PowerState s) => Guard(safety: widget.guard.safety, serverName: widget.guard.serverName, hostname: s.host, fresh: widget.guard.fresh);

  Future<void> _now(String action) async {
    final s = st;
    if (s == null || acting) return;
    final word = powerWord(action);
    final go = await confirmAction(context, _guardFor(s), ConfirmSpec(
      title: '$word ${s.host}?', action: '$word now', destructive: true, typeToConfirm: true,
      authReason: '$word ${s.host}', needs: (c) => c.powerNow, impacts: powerImpacts(action, s.host),
    ));
    if (!go || !mounted) return;
    final key = _keys[action] ??= newIdempotencyKey();
    setState(() { acting = true; error = null; });
    try {
      final r = await widget.client.powerNow(action, s.host, key);
      _keys.remove(action);
      if (!mounted) return;
      setState(() => done = action == 'poweroff'
          ? '${r.message.isEmpty ? '${s.host} is shutting down now.' : r.message} It will not come back by itself: start it again from your provider\'s console or its power button.'
          : '${r.message.isEmpty ? '${s.host} is restarting now.' : r.message} This app loses the connection for a few minutes, then it is back.');
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (e.status != 0) _keys.remove(action); // refused: a new tap is a new request; no answer: the same key again
      if (mounted) setState(() => error = e.status == 0 ? '${e.message} Tap again to retry; it will not be done twice.' : e.message);
      if (e.status != 0) await _load();
    } catch (_) {
      if (mounted) setState(() => error = 'Something unexpected went wrong. Pull down to see how things stand before trying again.');
    }
    if (mounted) setState(() => acting = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = st;
    return Scaffold(
      appBar: plainBar(),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 28), children: [
          PageHeading('Restart or shut down', subtitle: s?.host ?? widget.serverName),
          if (done != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(done!, color: c.ok)),
          if (error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(error!)),
          if (loading && s == null) const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())),
          if (s != null && done == null) ...[
            if (s.busy) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice('A software update is running (${s.updateRunning}). Wait until it has finished: stopping it half way can break packages.', color: c.warn)),
            if (s.rebootRequired) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice('Updates are waiting for a restart.', color: c.brand)),
            if (s.canNow) ..._direct(s)
            else if (s.canRequest && widget.onAskApproval != null) ..._ask(s)
            else Panel(child: Text('Your role cannot restart or shut down this server from the phone.', style: TextStyle(color: c.muted))),
            if (!s.canNow) Padding(padding: const EdgeInsets.only(top: 12), child: Text(
                s.allowed ? 'Only an administrator\'s full (not read-only) phone can do this directly.'
                    : 'To do this directly from an administrator\'s phone, an administrator switches it on in the web panel: Updates, Scheduled reboot, Phone.',
                style: TextStyle(color: c.muted, fontSize: 12.5))),
          ],
        ]),
      ),
    );
  }

  List<Widget> _direct(PowerState s) {
    final c = context.c;
    return [
      Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Restart', style: TextStyle(color: c.ink, fontSize: 16, fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text('Stops everything for a few minutes, then it comes back by itself.', style: TextStyle(color: c.muted, fontSize: 13.5)),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: acting || s.busy ? null : () => _now('reboot'),
          icon: const Icon(Icons.restart_alt_rounded), label: const Text('Restart now'),
        ),
      ])),
      const SizedBox(height: 12),
      Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Shut down', style: TextStyle(color: c.ink, fontSize: 16, fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text('Turns the server off. It does not come back by itself: you need your provider\'s console or the power button to start it again.', style: TextStyle(color: c.bad, fontSize: 13.5)),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(foregroundColor: c.bad),
          onPressed: acting || s.busy ? null : () => _now('poweroff'),
          icon: const Icon(Icons.power_settings_new_rounded), label: const Text('Shut down'),
        ),
      ])),
    ];
  }

  List<Widget> _ask(PowerState s) {
    final c = context.c;
    Widget row(String action, IconData icon) => ListTile(
          leading: Icon(icon),
          title: Text('Ask to ${powerWord(action).toLowerCase()}'),
          subtitle: Text(s.waiting(action) ? 'Already waiting for approval' : 'A different administrator approves it'),
          enabled: !s.waiting(action) && !acting,
          onTap: () => widget.onAskApproval!(action),
        );
    return [
      Panel(padding: const EdgeInsets.symmetric(vertical: 4), child: Column(children: [
        row('reboot', Icons.restart_alt_rounded),
        row('poweroff', Icons.power_settings_new_rounded),
      ])),
      Padding(padding: const EdgeInsets.only(top: 8), child: Text('From this phone, ${approvalActionWord('reboot').toLowerCase()} and shut down need a second administrator.', style: TextStyle(color: c.muted, fontSize: 12.5))),
    ];
  }
}
