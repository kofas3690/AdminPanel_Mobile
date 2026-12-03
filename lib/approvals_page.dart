import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'approvals.dart';
import 'backups.dart' show newIdempotencyKey;
import 'confirm.dart';
import 'models.dart';
import 'safety.dart';
import 'ui.dart';

/// Two people must agree before a risky action runs: one asks, a different administrator approves, and the panel does it.
/// Every load has a timeout (inside PanelClient) and an error fallback; the only start-up work is one guarded load.
class ApprovalsPage extends StatefulWidget {
  final PanelClient client;
  final String serverName;
  final Guard guard;
  final bool canRequest, canDecide; // from the capabilities; the panel checks again on every call
  final String? initialRequest; // open the request sheet for this action straight away (from the Backups, Updates or Restart screen)
  final bool withPower; // the panel knows poweroff (6.93.0): offer Shut down too
  final Future<void> Function() onRevoked;
  final VoidCallback? onChanged;
  const ApprovalsPage({super.key, required this.client, required this.serverName, required this.guard, required this.canRequest, required this.canDecide, required this.onRevoked, this.initialRequest, this.onChanged, this.withPower = false});
  @override
  State<ApprovalsPage> createState() => _ApprovalsPageState();
}

class _ApprovalsPageState extends State<ApprovalsPage> {
  ApprovalsOverview? ov;
  String? error, note;
  bool loading = true, acting = false, _inflight = false;
  DateTime _loadedAt = DateTime.now();
  Timer? _poll, _tick;
  final Map<String, String> _keys = {}; // one key per request being sent, kept while the answer is unknown

  @override
  void initState() {
    super.initState();
    _load();
    _poll = Timer.periodic(const Duration(seconds: 15), (_) => _load(quiet: true));
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && (ov?.pending.isNotEmpty ?? false)) setState(() {});
    });
    final first = widget.initialRequest;
    if (first != null && widget.canRequest) WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _request(first); });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _load({bool quiet = false}) async {
    if (_inflight) return;
    _inflight = true;
    if (!quiet && mounted) setState(() => loading = true);
    try {
      final o = await widget.client.approvals();
      if (!mounted) return;
      setState(() { ov = o; error = null; loading = false; _loadedAt = DateTime.now(); });
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (!mounted) return;
      setState(() {
        if (!quiet || ov == null) error = e.oldPanel ? 'This panel does not support approvals. Update the panel to 6.10.0 or newer.' : e.message;
        loading = false;
      });
    } catch (_) {
      if (mounted) setState(() { if (!quiet || ov == null) error = 'Something unexpected went wrong while loading approvals.'; loading = false; });
    } finally {
      _inflight = false;
    }
  }

  int _left(Approval a) {
    final s = a.secondsLeft ?? 0;
    return s - DateTime.now().difference(_loadedAt).inSeconds;
  }

  Future<void> _send(String keyName, Future<void> Function(String key) call, String done) async {
    final key = _keys[keyName] ??= newIdempotencyKey();
    setState(() { acting = true; note = null; });
    String msg;
    try {
      await call(key);
      _keys.remove(keyName);
      msg = done;
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (e.status == 0) {
        msg = '${e.message} Tap again to retry; it will not be done twice.'; // keep the key: same request again
      } else {
        _keys.remove(keyName);
        msg = e.message;
      }
    } catch (_) {
      msg = 'Something unexpected went wrong. Check the list before trying again.';
    }
    if (!mounted) return;
    setState(() { acting = false; note = msg; });
    widget.onChanged?.call();
    await _load(quiet: true);
  }

  Future<void> _request(String action) async {
    if (acting) return;
    final word = approvalActionWord(action);
    final ttl = ((ov?.ttlSeconds ?? 600) / 60).round();
    final go = await confirmAction(context, widget.guard, ConfirmSpec(
      title: 'Ask for approval: $word on ${widget.serverName}?', action: 'Send request',
      authReason: 'Ask for approval on ${widget.serverName}',
      needs: (c) => c.approvalRequest,
      impacts: [
        'Nothing happens yet. A different administrator has to approve it within $ttl minutes.',
        'Only then does the panel run it, under the approver\'s name.',
        'You can cancel the request until it is approved.',
        'The panel records who asked.',
      ],
    ));
    if (!go || !mounted) return;
    await _send('req:$action', (k) => widget.client.requestApproval(k, action), 'Request sent. Waiting for a second administrator.');
  }

  Future<void> _approve(Approval a) async {
    if (acting) return;
    final reboot = a.action == 'reboot' || a.action == 'poweroff';
    final go = await confirmAction(context, widget.guard, ConfirmSpec(
      title: '${a.label}?', action: 'Approve and run', destructive: reboot, typeToConfirm: reboot,
      authReason: 'Approve: ${a.label}',
      needs: (c) => c.approvalDecide,
      impacts: [
        'Requested by ${a.requester}${a.note.isEmpty ? '' : ': ${a.note}'}.',
        switch (a.action) {
          'reboot' => 'The server restarts right now. Every service stops for a minute or so and everyone signed in is cut off.',
          'poweroff' => 'The server shuts down right now and does NOT come back by itself: it needs the provider\'s console or its power button.',
          'updates_install' => 'All waiting updates are installed now. It cannot be stopped safely once it has started.',
          'backup_run' => 'A backup starts now. It uses some CPU and disk until it finishes.',
          _ => 'The panel runs it now.',
        },
        'It runs once, under your name.',
        'The panel records who asked and who approved.',
      ],
    ));
    if (!go || !mounted) return;
    await _send('ok:${a.id}', (k) => widget.client.approve(a.id, k), 'Approved. ${a.label} has started.');
  }

  Future<void> _reject(Approval a) async {
    if (acting) return;
    final go = await confirmAction(context, widget.guard, ConfirmSpec(
      title: 'Reject: ${a.label}?', action: 'Reject', authReason: 'Reject: ${a.label}', needs: (c) => c.approvalDecide,
      impacts: ['Nothing is run.', '${a.requester} can ask again.', 'The panel records the decision.'],
    ));
    if (!go || !mounted) return;
    await _send('no:${a.id}', (k) => widget.client.rejectApproval(a.id, k), 'Rejected.');
  }

  Future<void> _cancel(Approval a) async {
    if (acting) return;
    await _send('x:${a.id}', (k) => widget.client.cancelApproval(a.id, k), 'Request cancelled.');
  }

  Future<void> _policy({bool? updates, bool? backup}) async {
    if (acting) return;
    final on = updates ?? backup ?? false;
    final what = updates != null ? 'installing updates' : 'running a backup';
    final go = await confirmAction(context, widget.guard, ConfirmSpec(
      title: on ? 'Require approval for $what?' : 'Stop requiring approval for $what?', action: on ? 'Require approval' : 'Stop requiring', authReason: 'Change the approval policy',
      needs: (c) => c.approvalDecide,
      impacts: [
        on ? 'From a phone, $what then needs a second administrator to approve it.' : 'Phones can do this directly again.',
        'The web panel is not affected.',
        'The panel records who changed this.',
      ],
    ));
    if (!go || !mounted) return;
    await _send('policy', (k) => widget.client.setApprovalPolicy(k, updates: updates, backup: backup), 'Policy saved.');
  }

  Future<void> _pickRequest() async {
    final pendingActions = {for (final a in ov?.pending ?? <Approval>[]) a.action};
    final v = await showModalBottomSheet<String>(
      context: context, showDragHandle: true, useSafeArea: true,
      builder: (c) => Column(mainAxisSize: MainAxisSize.min, children: [
        const Padding(padding: EdgeInsets.fromLTRB(20, 0, 20, 8), child: Align(alignment: Alignment.centerLeft, child: Text('Ask for approval to', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)))),
        for (final a in approvalActionNames.where((a) => a != 'poweroff' || widget.withPower)) ListTile(
          leading: Icon(_icon(a)),
          title: Text(approvalActionWord(a)),
          subtitle: pendingActions.contains(a) ? const Text('Already waiting for approval') : null,
          enabled: !pendingActions.contains(a),
          onTap: () => Navigator.pop(c, a),
        ),
        const SizedBox(height: 12),
      ]),
    );
    if (v != null && mounted) await _request(v);
  }

  @override
  Widget build(BuildContext context) {
    final o = ov;
    final c = context.c;
    return Scaffold(
      appBar: plainBar(),
      body: RefreshIndicator(
        onRefresh: () => _load(),
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 28), children: [
          const PageHeading('Approvals', subtitle: 'Two people must agree before these run.'),
          if (note != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(note!, color: c.brand)),
          if (error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(error!)),
          if (loading && o == null) const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())),
          if (o != null) ...[
            if (widget.canRequest) Padding(padding: const EdgeInsets.only(bottom: 12), child: SizedBox(width: double.infinity, child: FilledButton.icon(
              onPressed: acting ? null : _pickRequest, icon: const Icon(Icons.how_to_reg_rounded), label: const Text('Ask for approval'),
            ))),
            if (o.pending.isEmpty) Panel(child: Text('Nothing is waiting for approval.', style: TextStyle(color: c.muted))),
            for (final a in o.pending) _pendingCard(a),
            if (o.recent.isNotEmpty) ...[
              const SectionTitle('Recent'),
              for (final a in o.recent) _recentRow(a),
            ],
            if (widget.canDecide) ...[
              const SectionTitle('Policy'),
              Panel(padding: const EdgeInsets.symmetric(vertical: 4), child: Column(children: [
                SwitchListTile(value: o.requireUpdates, onChanged: acting ? null : (v) => _policy(updates: v), title: const Text('Installing updates needs approval'), subtitle: const Text('From a phone. The web panel is not affected.')),
                SwitchListTile(value: o.requireBackup, onChanged: acting ? null : (v) => _policy(backup: v), title: const Text('Running a backup needs approval'), subtitle: const Text('From a phone. The web panel is not affected.')),
                ListTile(leading: const Icon(Icons.lock_outline_rounded), title: Text(widget.withPower ? 'Restarting and shutting down need approval' : 'Rebooting always needs approval'),
                    subtitle: Text(widget.withPower ? 'Unless the web panel lets administrators\' phones do it directly.' : 'A phone can only reboot through an approval.')),
              ])),
            ],
            Padding(padding: const EdgeInsets.only(top: 12), child: Text('A request lasts ${(o.ttlSeconds / 60).round()} minutes. Nobody can approve their own request. Pull down to refresh.', style: TextStyle(color: c.muted, fontSize: 12.5))),
          ],
        ]),
      ),
    );
  }

  IconData _icon(String action) => switch (action) {
        'reboot' => Icons.restart_alt_rounded,
        'poweroff' => Icons.power_settings_new_rounded,
        'updates_install' => Icons.system_update_alt_rounded,
        _ => Icons.backup_rounded,
      };

  Widget _pendingCard(Approval a) {
    final c = context.c;
    final left = _left(a);
    final expired = left <= 0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          IconBadge(_icon(a.action), c.warn, size: 40),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(a.label, style: TextStyle(color: c.ink, fontWeight: FontWeight.w800, fontSize: 15.5)),
            Text('Requested by ${a.mine ? 'you' : a.requester} - ${formatAge(DateTime.now().millisecondsSinceEpoch ~/ 1000 - a.created)}', style: TextStyle(color: c.muted, fontSize: 12.5)),
          ])),
          Pill(expired ? 'Expired' : a.mine ? 'Waiting' : 'Pending', expired ? c.muted : c.warn),
        ]),
        if (a.note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(a.note, style: TextStyle(color: c.ink, fontSize: 13.5))),
        const SizedBox(height: 10),
        Container(
          width: double.infinity, padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(12)),
          child: Text(
            expired ? 'This request has run out of time. Pull down to refresh.' : a.canApprove ? 'Expires in ${leftText(left)}. You can approve it because you did not ask for it.' : a.mine ? 'Expires in ${leftText(left)}. Needs a second administrator to approve. You can\'t approve your own request.' : 'Expires in ${leftText(left)}. Only an administrator with a full phone can approve.',
            style: TextStyle(color: c.muted, fontSize: 12.5),
          ),
        ),
        if (!expired && (a.canApprove || a.canCancel)) Padding(padding: const EdgeInsets.only(top: 10), child: Row(children: [
          if (a.canApprove) ...[
            Expanded(child: OutlinedButton(onPressed: acting ? null : () => _reject(a), child: const Text('Reject'))),
            const SizedBox(width: 10),
            Expanded(child: FilledButton(onPressed: acting ? null : () => _approve(a), child: const Text('Approve'))),
          ] else
            Expanded(child: OutlinedButton(onPressed: acting ? null : () => _cancel(a), child: const Text('Cancel request'))),
        ])),
      ])),
    );
  }

  Widget _recentRow(Approval a) {
    final c = context.c;
    final col = a.state == 'done' ? c.ok : a.state == 'failed' ? c.bad : c.muted;
    final who = a.decider == null ? '' : ' - ${a.state == 'done' ? 'approved' : a.state == 'rejected' ? 'rejected' : 'by'} ${a.decider}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Panel(
        padding: const EdgeInsets.all(12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          IconBadge(_icon(a.action), col, size: 36),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${a.label} - asked by ${a.requester}', style: TextStyle(color: c.ink, fontSize: 14, fontWeight: FontWeight.w700)),
            Text('${formatWhen(DateTime.fromMillisecondsSinceEpoch((a.decided ?? a.created) * 1000))}$who${a.result.isEmpty || a.state == 'done' ? '' : '\n${a.result}'}', style: TextStyle(color: c.muted, fontSize: 12.5)),
          ])),
          const SizedBox(width: 8),
          Pill(approvalStateWord(a.state), col),
        ]),
      ),
    );
  }
}
