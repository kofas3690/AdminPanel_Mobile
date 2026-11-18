import 'dart:async';
import 'package:flutter/material.dart';
import 'api.dart';
import 'models.dart';
import 'ui.dart';

class UpdatesPage extends StatefulWidget {
  final PanelClient client;
  final bool canChange; // false for viewers and look-only phones
  const UpdatesPage({super.key, required this.client, required this.canChange});
  @override
  State<UpdatesPage> createState() => _UpdatesPageState();
}

class _UpdatesPageState extends State<UpdatesPage> {
  UpdatesOverview? ov;
  RebootInfo? rb;
  ScheduleInfo? sc;
  String? error, scheduleError;
  bool loading = true, busy = false;
  JobState? job;
  final List<String> log = [];
  int since = 0;
  Timer? poll;

  @override
  void initState() { super.initState(); _loadAll(); _attach(); }

  @override
  void dispose() { poll?.cancel(); super.dispose(); }

  Future<void> _loadAll() async {
    try {
      final o = await widget.client.updates();
      if (mounted) setState(() { ov = o; error = null; });
    } on ApiError catch (e) {
      if (mounted) setState(() => error = e.message);
    }
    try {
      final r = await widget.client.rebootInfo();
      if (mounted) setState(() => rb = r);
    } on ApiError catch (_) {}
    try {
      final s = await widget.client.schedule();
      if (mounted) setState(() { sc = s; scheduleError = null; });
    } on ApiError catch (e) {
      if (mounted) setState(() => scheduleError = e.message);
    }
    if (mounted) setState(() => loading = false);
  }

  /// If a job is already running (started from the web panel, say), follow it.
  Future<void> _attach() async {
    try {
      final j = await widget.client.job();
      if (j.running) _follow(j.id, fromStart: true);
    } on ApiError catch (_) {}
  }

  void _follow(String id, {bool fromStart = false}) {
    poll?.cancel();
    since = 0;
    log.clear();
    setState(() => job = JobState(id, '', 'running', null, const [], 0));
    poll = Timer.periodic(const Duration(seconds: 2), (_) async {
      try {
        final j = await widget.client.job(id: id, since: since);
        if (!mounted) return;
        setState(() { log.addAll(j.lines); since = j.next; job = j; });
        if (j.finished) { poll?.cancel(); _loadAll(); }
      } on ApiError catch (e) {
        if (mounted) setState(() => error = e.message);
      }
    });
  }

  Future<bool> _confirm(String title, String text, String go) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title), content: Text(text),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(go)),
          ],
        ),
      ) ?? false;

  void _say(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _run(String kind) async {
    final upgrade = kind == 'upgrade';
    if (upgrade && !await _confirm('Install updates?', 'The panel will install ${ov?.packages.length ?? 'all'} pending updates now. Some services may restart.', 'Install')) return;
    setState(() => busy = true);
    try {
      final id = await widget.client.startUpdates(kind);
      if (mounted) _follow(id);
    } on ApiError catch (e) {
      if (mounted) _say(e.message);
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _book(DateTime when) async {
    final now = sc?.now ?? DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final mins = minutesUntil(when, DateTime.now());
    if (!await _confirm('Restart the server?', 'It will restart at about ${formatWhen(when)} (your phone\'s time). Anyone using it then will be disconnected.', 'Schedule')) return;
    setState(() => busy = true);
    try {
      final s = await widget.client.setRestart(now + mins * 60);   // relative to the SERVER clock
      if (mounted) setState(() => sc = s);
      _say('Restart scheduled');
    } on ApiError catch (e) {
      _say(e.message);
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _pick() async {
    final d = await showDatePicker(context: context, initialDate: DateTime.now().add(const Duration(days: 1)),
        firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 29)));
    if (d == null || !mounted) return;
    final t = await showTimePicker(context: context, initialTime: const TimeOfDay(hour: 3, minute: 0));
    if (t == null) return;
    _book(DateTime(d.year, d.month, d.day, t.hour, t.minute));
  }

  Future<void> _cancel() async {
    setState(() => busy = true);
    try {
      final s = await widget.client.cancelRestart();
      if (mounted) setState(() => sc = s);
      _say('Scheduled restart cancelled');
    } on ApiError catch (e) {
      _say(e.message);
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final o = ov, s = sc;
    final running = job?.running ?? false;
    final needsRestart = (rb?.required ?? o?.rebootRequired) == true;
    return Scaffold(
      appBar: AppBar(title: const Text('Updates and restart')),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadAll,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 28), children: [
                if (error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(error!)),
                Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    IconBadge(Icons.system_update_alt_rounded, (o?.packages.isEmpty ?? true) ? Palette.ok : Palette.brand, size: 48),
                    const SizedBox(width: 14),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(o == null ? 'Software updates' : o.packages.isEmpty ? 'Up to date' : '${o.packages.length} updates waiting',
                          style: const TextStyle(color: Palette.ink, fontSize: 17, fontWeight: FontWeight.w700)),
                      Text(o == null ? '' : '${o.securityCount} security  -  lists refreshed ${formatAge(o.cacheAge)}',
                          style: const TextStyle(color: Palette.muted, fontSize: 13)),
                    ])),
                  ]),
                  const SizedBox(height: 14),
                  if (widget.canChange)
                    Row(children: [
                      Expanded(child: OutlinedButton(onPressed: busy || running ? null : () => _run('update'), child: const Text('Check'))),
                      const SizedBox(width: 10),
                      Expanded(flex: 2, child: FilledButton(onPressed: busy || running || (o?.packages.isEmpty ?? true) ? null : () => _run('upgrade'), child: const Text('Install updates'))),
                    ])
                  else
                    const Notice('Look only: this phone cannot install updates.', color: Palette.muted),
                  if (job != null && job!.id.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    if (running) const Padding(padding: EdgeInsets.only(bottom: 8), child: LinearProgressIndicator()),
                    Row(children: [
                      Text(running ? 'Working...' : job!.status == 'done' ? 'Finished' : 'Failed (code ${job!.returncode})',
                          style: TextStyle(fontWeight: FontWeight.w600, color: job!.status == 'failed' ? Palette.bad : Palette.ink)),
                    ]),
                    Container(
                      margin: const EdgeInsets.only(top: 8), padding: const EdgeInsets.all(10), height: 180, width: double.infinity,
                      decoration: BoxDecoration(color: Palette.code, borderRadius: BorderRadius.circular(12)),
                      child: SingleChildScrollView(reverse: true, child: SelectableText(log.join('\n'), style: const TextStyle(fontFamily: 'monospace', fontSize: 11, color: Palette.ink))),
                    ),
                  ],
                ])),
                if (o != null && o.packages.isNotEmpty && !running) ...[
                  const SectionTitle('Waiting to install'),
                  Panel(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(children: [
                      for (var i = 0; i < o.packages.length && i < 40; i++) ...[
                        if (i > 0) const Divider(),
                        ListTile(
                          dense: true,
                          leading: Icon(o.packages[i].security ? Icons.shield_rounded : Icons.circle, size: o.packages[i].security ? 18 : 8, color: o.packages[i].security ? Palette.warn : Palette.muted),
                          title: Text(o.packages[i].name, style: const TextStyle(color: Palette.ink, fontWeight: FontWeight.w600)),
                          subtitle: Text('${o.packages[i].oldVersion} -> ${o.packages[i].newVersion}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Palette.muted)),
                        ),
                      ],
                      if (o.packages.length > 40) Padding(padding: const EdgeInsets.all(12), child: Text('...and ${o.packages.length - 40} more', style: const TextStyle(color: Palette.muted))),
                    ]),
                  ),
                ],
                const SectionTitle('Restart'),
                Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    IconBadge(needsRestart ? Icons.restart_alt_rounded : Icons.check_circle_rounded, needsRestart ? Palette.warn : Palette.ok, size: 48),
                    const SizedBox(width: 14),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(needsRestart ? 'A restart is needed' : 'No restart needed', style: const TextStyle(color: Palette.ink, fontSize: 17, fontWeight: FontWeight.w700)),
                      if (needsRestart && rb != null && (rb!.days != null || rb!.packages.isNotEmpty))
                        Text('${rb!.days != null ? 'For ${rb!.days} days' : ''}${rb!.days != null && rb!.packages.isNotEmpty ? ': ' : ''}${rb!.packages.take(3).join(', ')}',
                            maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Palette.muted, fontSize: 13)),
                      if (rb?.kernelBehind == true) const Text('The running kernel is older than the installed one.', style: TextStyle(color: Palette.muted, fontSize: 13)),
                    ])),
                  ]),
                  if (scheduleError != null) Padding(padding: const EdgeInsets.only(top: 12), child: Notice(scheduleError!)),
                  if (s != null && s.scheduled && s.epoch != null) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(color: Palette.tint(Palette.brand), borderRadius: BorderRadius.circular(14)),
                      child: Row(children: [
                        const Icon(Icons.schedule_rounded, color: Palette.brand),
                        const SizedBox(width: 12),
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('Booked for ${formatWhen(DateTime.fromMillisecondsSinceEpoch(s.epoch! * 1000))}', style: const TextStyle(color: Palette.ink, fontWeight: FontWeight.w700)),
                          Text(s.mode == 'reboot' ? "In your phone's time" : 'A ${s.mode} is booked from the web panel', style: const TextStyle(color: Palette.muted, fontSize: 12.5)),
                        ])),
                        if (widget.canChange && s.mode == 'reboot') TextButton(onPressed: busy ? null : _cancel, child: const Text('Cancel')),
                      ]),
                    ),
                  ] else if (widget.canChange && s != null) ...[
                    const SizedBox(height: 14),
                    const Text('Schedule a restart', style: TextStyle(color: Palette.muted, fontSize: 13, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 8),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      ActionChip(label: const Text('In 30 min'), onPressed: busy ? null : () => _book(DateTime.now().add(const Duration(minutes: 30)))),
                      ActionChip(label: const Text('In 1 hour'), onPressed: busy ? null : () => _book(DateTime.now().add(const Duration(hours: 1)))),
                      ActionChip(label: const Text('At 03:00'), onPressed: busy ? null : () => _book(nextAtHour(DateTime.now(), 3))),
                      ActionChip(avatar: const Icon(Icons.edit_calendar_rounded, size: 18), label: const Text('Pick a time'), onPressed: busy ? null : _pick),
                    ]),
                  ],
                ])),
              ]),
            ),
    );
  }
}
