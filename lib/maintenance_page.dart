import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'backups.dart' show newIdempotencyKey;
import 'confirm.dart';
import 'maintenance.dart';
import 'models.dart';
import 'safety.dart';
import 'ui.dart';
import 'tips.dart';

/// Planned work: while a window with muting is open the panel holds new alerts (still recorded and listed, marked "Held",
/// but no badge and no notification). Admins start, plan and end windows; everyone with view access can look.
/// Same rules as the other action screens: confirmation + identity check, one Idempotency-Key per action kept while the
/// answer is unknown, every load with a timeout (inside PanelClient) and an error fallback, nothing blocking at start-up.
class MaintenancePage extends StatefulWidget {
  final PanelClient client;
  final String serverName;
  final bool canManage; // the `maintenance` capability
  final bool canAuto; // panel 7.9.59 (features.maintenance_auto): which updates start a window by themselves
  final Guard guard;
  final Future<void> Function() onRevoked;
  final VoidCallback? onChanged; // lets the dashboard refresh its banner
  const MaintenancePage({super.key, required this.client, required this.serverName, required this.canManage, this.canAuto = false, required this.guard, required this.onRevoked, this.onChanged});
  @override
  State<MaintenancePage> createState() => _MaintenancePageState();
}

class _MaintenancePageState extends State<MaintenancePage> {
  MaintOverview? o;
  String? error, note;
  bool loading = true, acting = false, _inflight = false;
  Timer? _timer;
  int minutes = 60;
  bool mute = true;
  DateTime? later; // null = start now
  final _reason = TextEditingController();
  String? _startKey; // kept until the panel gave a definite answer
  final Map<int, String> _endKeys = {};
  int _loadedAt = 0; // phone clock (seconds) when the panel last answered, for the countdown
  MaintAuto? auto; // panel 7.9.59
  String? autoBusy; // the source being switched
  final Map<String, String> _autoKeys = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _reason.dispose();
    super.dispose();
  }

  int get _nowMs => DateTime.now().millisecondsSinceEpoch;

  void _schedule() {
    _timer?.cancel();
    if (!mounted) return;
    _timer = Timer(Duration(seconds: (o?.active != null) ? 10 : 30), () => _load(quiet: true));
  }

  Future<void> _load({bool quiet = false}) async {
    if (_inflight) return;
    _inflight = true;
    if (!quiet && mounted) setState(() => loading = true);
    try {
      final ov = await widget.client.maintenance();
      MaintAuto? au = auto;
      if (widget.canAuto) {
        try {
          au = await widget.client.maintenanceAuto();
        } on ApiError catch (e) {
          if (e.unauthorised) rethrow;            // the switches are extra: the windows still show without them
        }
      }
      if (!mounted) return;
      setState(() { o = ov; auto = au; error = null; loading = false; _loadedAt = _nowMs ~/ 1000; });
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (!mounted) return;
      setState(() {
        error = e.oldPanel ? 'This panel does not support maintenance windows. Update the panel to 6.8.0 or newer.' : e.message;
        loading = false;
      });
    } catch (_) {
      if (mounted) setState(() { error = 'Something unexpected went wrong while loading maintenance windows.'; loading = false; });
    } finally {
      _inflight = false;
      _schedule();
    }
  }

  /// When the panel's clock reads the chosen local time: its clock now plus how far ahead the person picked.
  int? _startEpoch() {
    final l = later, ov = o;
    if (l == null) return null;
    final ahead = l.difference(DateTime.now()).inSeconds;
    final base = (ov != null && ov.serverNow > 0) ? ov.serverNow + (_nowMs ~/ 1000 - _loadedAt) : _nowMs ~/ 1000;
    return base + ahead;
  }

  Future<void> _pickLater() async {
    final now = DateTime.now();
    final d = await showDatePicker(context: context, initialDate: later ?? now, firstDate: now, lastDate: now.add(const Duration(days: 30)));
    if (d == null || !mounted) return;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(later ?? now.add(const Duration(hours: 1))));
    if (t == null || !mounted) return;
    final pick = DateTime(d.year, d.month, d.day, t.hour, t.minute);
    if (!pick.isAfter(now)) {
      setState(() => note = 'Pick a time in the future, or choose "Now".');
      return;
    }
    setState(() { later = pick; note = null; });
  }

  Future<void> _start() async {
    if (acting) return;
    final reason = _reason.text.trim();
    final when = later;
    final go = await confirmAction(context, widget.guard, ConfirmSpec(
      title: when == null ? 'Start maintenance on ${widget.serverName}?' : 'Plan maintenance on ${widget.serverName}?',
      action: when == null ? 'Start' : 'Plan it',
      authReason: 'Maintenance window on ${widget.serverName}',
      needs: (c) => c.maintenance,
      impacts: [
        when == null ? 'The window opens now and lasts ${minutesText(minutes)}.' : 'The window opens at ${formatWhen(when)} (your phone\'s time) and lasts ${minutesText(minutes)}.',
        if (mute) 'New alerts are held: still recorded and listed as "Held", but no badge and no notification. Alerts that are still active when it ends are announced again.' else 'Alerts are NOT muted; the window is only a note.',
        'You can end it early at any time.',
        'The panel records who did this.',
      ],
    ));
    if (!go || !mounted) return;
    final key = _startKey ??= newIdempotencyKey();
    setState(() { acting = true; note = null; });
    String msg;
    try {
      await widget.client.startMaintenance(key, minutes: minutes, reason: reason, mute: mute, start: _startEpoch());
      _startKey = null;
      _reason.clear();
      later = null;
      msg = when == null ? 'Maintenance started.' : 'Maintenance planned.';
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (e.status == 0) {
        msg = '${e.message} Tap again to retry; it will not be created twice.'; // keep the key: same request again
      } else {
        _startKey = null;
        msg = e.message;
      }
    } catch (_) {
      msg = 'Something unexpected went wrong. Check the list below before trying again.';
    }
    if (!mounted) return;
    setState(() { acting = false; note = msg; });
    widget.onChanged?.call();
    await _load(quiet: true);
  }

  Future<void> _end(MaintWindow w) async {
    if (acting) return;
    final go = await confirmAction(context, widget.guard, ConfirmSpec(
      title: w.scheduled ? 'Cancel the planned window?' : 'End maintenance now?',
      action: w.scheduled ? 'Cancel window' : 'End now',
      destructive: false,
      authReason: 'End maintenance on ${widget.serverName}',
      needs: (c) => c.maintenance,
      impacts: [
        if (w.active) 'Alerts are no longer held. Anything still wrong will be announced.',
        if (w.scheduled) 'Nothing will be held at the planned time.',
        'The panel records who did this.',
      ],
    ));
    if (!go || !mounted) return;
    final key = _endKeys[w.id] ??= newIdempotencyKey();
    setState(() { acting = true; note = null; });
    String msg;
    try {
      await widget.client.endMaintenance(w.id, key);
      _endKeys.remove(w.id);
      msg = w.scheduled ? 'Window cancelled.' : 'Maintenance ended.';
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (e.status == 0) {
        msg = '${e.message} Tap again to retry.';
      } else {
        _endKeys.remove(w.id);
        msg = e.message;
      }
    } catch (_) {
      msg = 'Something unexpected went wrong. Check the list below.';
    }
    if (!mounted) return;
    setState(() { acting = false; note = msg; });
    widget.onChanged?.call();
    await _load(quiet: true);
  }

  static const _autoWords = {
    'containers': 'While the daily container and stack updates recreate them, so a restart does not page anyone.',
    'system': 'While the server installs its automatic system updates (unattended-upgrades, or dnf on Fedora and RHEL).',
    'manual': 'When an administrator starts updates: Update all on this phone, or Upgrade on the web panel.',
  };

  Future<void> _setAuto(MaintSource s, bool value) async {
    final a = auto;
    if (a == null || autoBusy != null) return;
    final go = await confirmAction(context, widget.guard, ConfirmSpec(
      title: value ? 'Hold alerts during: ${s.title.toLowerCase()}?' : 'Stop holding alerts during: ${s.title.toLowerCase()}?',
      action: value ? 'Turn on' : 'Turn off',
      authReason: 'Maintenance during updates on ${widget.serverName}',
      needs: (c) => c.maintenance,
      impacts: value
          ? ['The panel starts a maintenance window by itself while these run, and ends it 2 minutes after.',
              'Alerts are held and uptime monitors paused meanwhile. Anything still wrong when it ends is sent then.']
          : ['Alerts during these updates are sent as they happen.'],
    ));
    if (!go || !mounted) return;
    final body = a.withOne(s.id, value);
    final k = '${s.id} $value';
    final key = _autoKeys[k] ??= newIdempotencyKey();
    setState(() { autoBusy = s.id; note = null; });
    String? msg;
    try {
      final r = await widget.client.setMaintenanceAuto(body, key);
      _autoKeys.remove(k);
      if (mounted) setState(() => auto = r);
      msg = value ? 'Saved: a window opens during ${s.title.toLowerCase()}.' : 'Saved.';
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (e.status != 0) _autoKeys.remove(k);
      msg = e.status == 0 ? '${e.message} Tap again to retry.' : e.message;
    } catch (_) {
      msg = 'Something unexpected went wrong.';
    }
    if (mounted) setState(() { autoBusy = null; note = msg; });
  }

  Widget _autoCard(MaintAuto a) => Panel(padding: const EdgeInsets.symmetric(vertical: 4), child: Column(children: [
        for (var i = 0; i < a.sources.length; i++) ...[
          if (i > 0) const Divider(),
          SwitchListTile(
            value: a.sources[i].on,
            onChanged: !widget.canManage || autoBusy != null ? null : (v) => _setAuto(a.sources[i], v),
            title: Text(a.sources[i].title, style: TextStyle(color: context.c.ink, fontWeight: FontWeight.w600, fontSize: 14.5)),
            subtitle: Text(
              (_autoWords[a.sources[i].id] ?? '') + (a.sources[i].window != null ? '\nA window is on now, until ${_clock(a.sources[i].window!.end)}.' : ''),
              style: TextStyle(color: context.c.muted, fontSize: 12.5)),
            secondary: autoBusy == a.sources[i].id ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : null,
          ),
        ],
      ]));

  String _clock(int epoch) => formatWhen(DateTime.fromMillisecondsSinceEpoch(epoch * 1000));

  int? _left(MaintWindow w) {
    final s = w.secondsLeft;
    if (s == null) return null;
    final r = s - (_nowMs ~/ 1000 - _loadedAt);
    return r < 0 ? 0 : r;
  }

  Widget _activeCard(MaintWindow w) {
    final left = _left(w);
    return Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        IconBadge(Icons.construction_rounded, context.c.warn, size: 44),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Maintenance in progress', style: TextStyle(color: context.c.ink, fontSize: 16.5, fontWeight: FontWeight.w800)),
          if (w.reason.isNotEmpty) Text(w.reason, style: TextStyle(color: context.c.muted, fontSize: 13.5)),
          if (startedByUpdate(w)) Text('Started by the panel for an update. It ends 2 minutes after the update.', style: TextStyle(color: context.c.muted, fontSize: 12.5)),
        ])),
      ]),
      const SizedBox(height: 12),
      Text(left == null ? 'Ends ${_clock(w.end)}' : 'About ${fmtLeft(left)} left (ends ${_clock(w.end)})', style: TextStyle(color: context.c.ink, fontSize: 14)),
      const SizedBox(height: 4),
      Text(w.mute ? '${w.held} alert${w.held == 1 ? '' : 's'} held so far.' : 'Alerts are not muted.', style: TextStyle(color: context.c.muted, fontSize: 13.5)),
      if (widget.canManage) Padding(padding: const EdgeInsets.only(top: 12), child: OutlinedButton.icon(
        onPressed: acting ? null : () => _end(w), icon: const Icon(Icons.stop_circle_outlined), label: const Text('End maintenance'),
      )),
    ]));
  }

  Widget _row(MaintWindow w, {bool cancellable = false}) => ListTile(
        dense: true,
        leading: Icon(w.cancelled ? Icons.cancel_outlined : w.scheduled ? Icons.schedule_rounded : Icons.check_circle_outline_rounded, color: context.c.muted),
        title: Text(w.reason.isEmpty ? 'Maintenance window' : w.reason, style: TextStyle(color: context.c.ink, fontWeight: FontWeight.w600)),
        subtitle: Text(
          '${_clock(w.start)}  -  ${minutesText(w.minutes)}${w.cancelled ? '  -  cancelled' : w.scheduled ? '' : '  -  ${w.held} held'}${startedByUpdate(w) ? '  -  by the panel' : ''}',
          style: TextStyle(color: context.c.muted),
        ),
        trailing: cancellable && widget.canManage ? TextButton(onPressed: acting ? null : () => _end(w), child: const Text('Cancel')) : null,
      );

  Widget _form() => Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('How long', style: TextStyle(color: context.c.muted, fontSize: 13)),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 4, children: [
          for (final m in windowChoices) ChoiceChip(label: Text(minutesText(m)), selected: minutes == m, onSelected: acting ? null : (_) => setState(() => minutes = m)),
        ]),
        const SizedBox(height: 12),
        Text('Starts', style: TextStyle(color: context.c.muted, fontSize: 13)),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          ChoiceChip(label: const Text('Now'), selected: later == null, onSelected: acting ? null : (_) => setState(() => later = null)),
          ChoiceChip(label: Text(later == null ? 'Later...' : formatWhen(later!)), selected: later != null, onSelected: acting ? null : (_) => _pickLater()),
        ]),
        const SizedBox(height: 12),
        TextField(onTapOutside: (_) => hideKeyboard(),
          controller: _reason, maxLength: 120, textInputAction: TextInputAction.done,
          decoration: const InputDecoration(labelText: 'Reason (optional)', hintText: 'Kernel update', border: OutlineInputBorder(), counterText: ''),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero, value: mute, onChanged: acting ? null : (v) => setState(() => mute = v),
          title: const Text('Hold alerts during the window'),
          subtitle: const Text('They stay in the list, marked "Held", without a badge or notification.'),
        ),
        SizedBox(width: double.infinity, child: FilledButton.icon(
          onPressed: acting ? null : _start,
          icon: acting ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.construction_rounded),
          label: Text(later == null ? 'Start maintenance' : 'Plan maintenance'),
        )),
      ]));

  @override
  Widget build(BuildContext context) {
    final v = o;
    return Scaffold(
      appBar: plainBar(),
      body: RefreshIndicator(
        onRefresh: () => _load(),
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 28), children: [
          PageHeading('Maintenance', subtitle: widget.serverName),
          const ScreenTip('maintenance'),   // 0.72.0
          if (error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(v == null ? error! : 'Could not refresh: $error\nWhat you see may be out of date.')),
          if (note != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(note!, color: context.c.brand)),
          if (v == null && loading) const Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator())),
          if (v != null) ...[
            if (v.active != null) _activeCard(v.active!) else Panel(child: Row(children: [
              IconBadge(Icons.notifications_active_rounded, context.c.ok, size: 40),
              const SizedBox(width: 12),
              Expanded(child: Text('No maintenance right now. Alerts arrive as usual.', style: TextStyle(color: context.c.ink, fontSize: 14.5))),
            ])),
            const SizedBox(height: 12),
            if (widget.canManage && v.active == null) _form()
            else if (!widget.canManage) Text('Only admins can start or plan maintenance.', style: TextStyle(color: context.c.muted, fontSize: 13))
            else Text('End the current window before planning another.', style: TextStyle(color: context.c.muted, fontSize: 13)),
            if (auto != null) ...[
              const SectionTitle('During updates'),
              _autoCard(auto!),
              if (!widget.canManage) Padding(padding: const EdgeInsets.only(top: 6), child: Text('Only admins can change these.', style: TextStyle(color: context.c.muted, fontSize: 12.5))),
            ],
            if (v.upcoming.isNotEmpty) ...[
              const SectionTitle('Planned'),
              Panel(padding: const EdgeInsets.symmetric(vertical: 4), child: Column(children: [
                for (var i = 0; i < v.upcoming.length; i++) ...[if (i > 0) const Divider(), _row(v.upcoming[i], cancellable: true)],
              ])),
            ],
            const SectionTitle('Recent'),
            if (v.past.isEmpty)
              Panel(child: Text('No finished windows yet.', style: TextStyle(color: context.c.muted)))
            else
              Panel(padding: const EdgeInsets.symmetric(vertical: 4), child: Column(children: [
                for (var i = 0; i < v.past.length; i++) ...[if (i > 0) const Divider(), _row(v.past[i])],
              ])),
          ],
        ]),
      ),
    );
  }
}

String fmtLeft(int s) => s < 60 ? 'under a minute' : s < 3600 ? '${s ~/ 60} min' : '${s ~/ 3600} h ${(s % 3600) ~/ 60} min';
