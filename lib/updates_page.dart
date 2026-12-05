import 'dart:async';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'api.dart';
import 'apt_busy.dart';
import 'md_lite.dart';
import 'release_notes.dart';
import 'confirm.dart';
import 'models.dart';
import 'panel_update.dart';
import 'safety.dart';
import 'ui.dart';

class UpdatesPage extends StatefulWidget {
  final PanelClient client;
  final bool canRunUpdates; // check and install
  final bool canScheduleRestart; // book or cancel a restart
  final Guard guard;
  final VoidCallback? onRequestApproval; // set when the panel makes installing updates approval-only for phones
  const UpdatesPage({super.key, required this.client, required this.canRunUpdates, required this.canScheduleRestart, required this.guard, this.onRequestApproval});
  @override
  State<UpdatesPage> createState() => _UpdatesPageState();
}

class _UpdatesPageState extends State<UpdatesPage> {
  UpdatesOverview? ov;
  RebootInfo? rb;
  ScheduleInfo? sc;
  PanelUpdate? pu; // is a newer AdminPanel out? (panel 6.51.0; null on older panels)
  AptBusy? ab; // who is holding apt (panel 6.57.0; null on older panels)
  ReleaseNotes? rn; // what is new since this version (panel 6.60.0; null on older panels)
  final Set<String> openNotes = {};
  Timer? abTimer;
  String? error, scheduleError;
  bool loading = true, busy = false;
  JobState? job;
  final List<String> log = [];
  int since = 0;
  Timer? poll;

  @override
  void initState() { super.initState(); _loadAll(); _attach(); }

  @override
  void dispose() { poll?.cancel(); abTimer?.cancel(); super.dispose(); }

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
    try {
      final u = await widget.client.panelUpdate();
      if (mounted) setState(() => pu = u);
    } catch (_) {
      // an older panel has no such call: show nothing
    }
    await _loadBusy();
    if (pu != null && pu!.newer) {
      try {
        final n = await widget.client.releaseNotes();
        if (mounted) {
          setState(() {
            rn = n;
            if (openNotes.isEmpty && n.newer.isNotEmpty) openNotes.add(n.newer.first.version); // the newest starts open
          });
        }
      } catch (_) {
        // an older panel has no release notes: the card shows only the link
      }
    }
    if (mounted) setState(() => loading = false);
  }

  /// Who is holding apt; while something is, look again every 5 seconds until apt is free.
  Future<void> _loadBusy() async {
    abTimer?.cancel();
    try {
      final b = await widget.client.aptBusy();
      if (!mounted) return;
      setState(() => ab = b);
      if (b.others.isNotEmpty) abTimer = Timer(Duration(seconds: 5), _loadBusy);
    } catch (_) {
      // an older panel has no such call: show nothing
    }
  }

  Widget _aptBusyCard(BuildContext context, AptBusy b) {
    final c = context.c;
    final list = b.others;
    return Padding(
      padding: EdgeInsets.only(bottom: 12),
      child: Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          IconBadge(Icons.lock_outline_rounded, c.warn, size: 44),
          SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(b.headline, style: TextStyle(color: c.ink, fontSize: 16, fontWeight: FontWeight.w700)),
            Text('Updates have to wait until it is done.', style: TextStyle(color: c.muted, fontSize: 13)),
          ])),
        ]),
        for (final x in list) ...[
          Divider(height: 22),
          Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text(x.title, style: TextStyle(color: c.ink, fontWeight: FontWeight.w600)),
            Pill(x.word, x.needsYou ? c.warn : c.muted),
          ]),
          SizedBox(height: 2),
          Text(x.detail, style: TextStyle(color: c.muted, fontSize: 12.5)),
          if (x.command.isNotEmpty)
            Container(
              margin: EdgeInsets.only(top: 6), padding: EdgeInsets.all(8), width: double.infinity,
              decoration: BoxDecoration(color: c.code, borderRadius: BorderRadius.circular(10)),
              child: SelectableText(x.command, style: TextStyle(fontFamily: 'monospace', fontSize: 11, color: c.ink)),
            ),
          if (x.hint.isNotEmpty) Padding(padding: EdgeInsets.only(top: 6), child: Text(x.hint, style: TextStyle(color: c.ink, fontSize: 13))),
        ],
        SizedBox(height: 10),
        Text('Never delete the lock files to get past this: that can break the package database. This refreshes by itself.',
            style: TextStyle(color: c.muted, fontSize: 12)),
      ])),
    );
  }

  Widget _panelUpdateCard(BuildContext context, PanelUpdate u) {
    final c = context.c;
    return Padding(
      padding: EdgeInsets.only(bottom: 12),
      child: Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          IconBadge(Icons.new_releases_rounded, c.brand, size: 44),
          SizedBox(width: 14),
          Expanded(child: Text(u.headline, style: TextStyle(color: c.ink, fontSize: 16, fontWeight: FontWeight.w700))),
        ]),
        SizedBox(height: 8),
        Text(u.detail, style: TextStyle(color: c.muted, fontSize: 13)),
        if (u.how.isNotEmpty)
          Container(
            margin: EdgeInsets.only(top: 10), padding: EdgeInsets.all(10), width: double.infinity,
            decoration: BoxDecoration(color: c.code, borderRadius: BorderRadius.circular(12)),
            child: SelectableText(u.how, style: TextStyle(fontFamily: 'monospace', fontSize: 11.5, color: c.ink)),
          ),
        SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (u.how.isNotEmpty)
            OutlinedButton.icon(
              onPressed: () async {
                try {
                  await Clipboard.setData(ClipboardData(text: u.how));
                  _say('Command copied.');
                } catch (_) {
                  _say('Could not copy. Press and hold the command to select it.');
                }
              },
              icon: Icon(Icons.copy_rounded), label: Text('Copy command')),
          if (u.url.isNotEmpty)
            OutlinedButton.icon(
              onPressed: () async {
                bool ok = false;
                try { ok = await launchUrl(Uri.parse(u.url), mode: LaunchMode.externalApplication); } catch (_) {}
                if (!ok) _say('Could not open the browser.');
              },
              icon: Icon(Icons.open_in_new_rounded), label: Text("What's new")),
        ]),
        if (rn != null && rn!.newer.isNotEmpty) ..._notes(context, rn!),
      ])),
    );
  }

  /// The release notes under the card (panel 6.60.0): each newer version, tap to open or close. Plain text only.
  List<Widget> _notes(BuildContext context, ReleaseNotes n) {
    final c = context.c;
    return [
      Divider(height: 24),
      Text(n.heading, style: TextStyle(color: c.ink, fontSize: 14, fontWeight: FontWeight.w700)),
      for (final r in n.newer) ...[
        InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => setState(() => openNotes.contains(r.version) ? openNotes.remove(r.version) : openNotes.add(r.version)),
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Row(children: [
              Icon(openNotes.contains(r.version) ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: c.muted, size: 20),
              SizedBox(width: 6),
              Text(r.version, style: TextStyle(color: c.ink, fontWeight: FontWeight.w600)),
              SizedBox(width: 8),
              Expanded(child: Text(r.sub, style: TextStyle(color: c.muted, fontSize: 12), overflow: TextOverflow.ellipsis)),
            ]),
          ),
        ),
        if (openNotes.contains(r.version)) ...[
          Container(
            width: double.infinity, padding: EdgeInsets.all(10),
            decoration: BoxDecoration(color: c.code, borderRadius: BorderRadius.circular(10)),
            child: MdLite(r.body), // headings, lists, tables and code as such (app 0.44.1); text only, never HTML
          ),
          if (r.url.isNotEmpty)
            TextButton.icon(
              onPressed: () async {
                bool ok = false;
                try { ok = await launchUrl(Uri.parse(r.url), mode: LaunchMode.externalApplication); } catch (_) {}
                if (!ok) _say('Could not open the browser.');
              },
              icon: Icon(Icons.open_in_new_rounded, size: 18), label: Text('Release page')),
        ],
      ],
      if (n.githubOff) Text(widget.client.packageTool == 'dnf' ? 'GitHub is not asked on this server, so only dnf\'s version is known (from the AdminPanel repository, when it is set up).' : 'GitHub is not asked on this server, so only apt\'s version is known.', style: TextStyle(color: c.muted, fontSize: 12)),
      if (n.githubError.isNotEmpty) Text('GitHub: ${n.githubError}.', style: TextStyle(color: c.muted, fontSize: 12)),
    ];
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
    setState(() => job = JobState(id, '', 'running', null, [], 0));
    poll = Timer.periodic(Duration(seconds: 2), (_) async {
      try {
        final j = await widget.client.job(id: id, since: since);
        if (!mounted) return;
        setState(() { log.addAll(j.lines); since = j.next; job = j; });
        if (j.finished) {
          poll?.cancel();
          _loadAll(); // also asks who is holding apt, so a lock failure shows the reason
        }
      } on ApiError catch (e) {
        if (mounted) setState(() => error = e.message);
      }
    });
  }

  void _say(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _run(String kind) async {
    final upgrade = kind == 'upgrade';
    if (upgrade) {
      final n = ov?.packages.length;
      final go = await confirmAction(context, widget.guard, ConfirmSpec(
        title: 'Install ${n == null ? 'all pending' : '$n'} updates?',
        action: 'Install now', destructive: true, typeToConfirm: true,
        authReason: 'Install updates on ${widget.guard.serverName}',
        needs: (c) => c.updatesRun,
        impacts: const [
          'The panel installs every pending update now.',
          'Some services may restart, and the phone may briefly lose contact with the server.',
          'It cannot be cancelled once it has started. A restart may be needed afterwards.',
          'The panel records who did this.',
        ],
      ));
      if (!go || !mounted) return;
    }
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
    final go = await confirmAction(context, widget.guard, ConfirmSpec(
      title: 'Schedule a restart?', action: 'Schedule', destructive: true,
      authReason: 'Schedule a restart of ${widget.guard.serverName}',
      needs: (c) => c.restartSchedule,
      impacts: [
        'The server restarts at about ${formatWhen(when)} (your phone\'s time).',
        'Everyone using it then is disconnected. You can cancel before that time.',
        'The panel records who did this.',
      ],
    ));
    if (!go || !mounted) return;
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
    final d = await showDatePicker(context: context, initialDate: DateTime.now().add(Duration(days: 1)),
        firstDate: DateTime.now(), lastDate: DateTime.now().add(Duration(days: 29)));
    if (d == null || !mounted) return;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: 3, minute: 0));
    if (t == null) return;
    _book(DateTime(d.year, d.month, d.day, t.hour, t.minute));
  }

  Future<void> _cancel() async {
    final go = await confirmAction(context, widget.guard, ConfirmSpec(
      title: 'Cancel the scheduled restart?', action: 'Cancel restart',
      authReason: 'Cancel the scheduled restart of ${widget.guard.serverName}',
      needs: (c) => c.restartSchedule,
      impacts: const ['The server will not restart at the booked time.', 'The panel records who did this.'],
    ));
    if (!go || !mounted) return;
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
      appBar: plainBar(),
      body: loading
          ? Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadAll,
              child: ListView(padding: EdgeInsets.fromLTRB(16, 4, 16, 28), children: [
                PageHeading('Updates', subtitle: o == null ? 'Software updates and restart' : '${o.packages.length} package${o.packages.length == 1 ? '' : 's'}${running ? ' - installing now' : ''}'),
                if (error != null) Padding(padding: EdgeInsets.only(bottom: 12), child: Notice(error!)),
                if (ab != null && ab!.others.isNotEmpty) _aptBusyCard(context, ab!),
                if (pu != null && pu!.newer) _panelUpdateCard(context, pu!),
                Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    IconBadge(Icons.system_update_alt_rounded, (o?.packages.isEmpty ?? true) ? context.c.ok : context.c.brand, size: 48),
                    SizedBox(width: 14),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(o == null ? 'Software updates' : o.packages.isEmpty ? 'Up to date' : '${o.packages.length} updates waiting',
                          style: TextStyle(color: context.c.ink, fontSize: 17, fontWeight: FontWeight.w700)),
                      Text(o == null ? '' : '${o.securityCount} security  -  lists refreshed ${formatAge(o.cacheAge)}',
                          style: TextStyle(color: context.c.muted, fontSize: 13)),
                    ])),
                  ]),
                  SizedBox(height: 14),
                  if (widget.canRunUpdates)
                    Row(children: [
                      Expanded(child: OutlinedButton(onPressed: busy || running ? null : () => _run('update'), child: Text('Check'))),
                      SizedBox(width: 10),
                      Expanded(flex: 2, child: FilledButton(onPressed: busy || running || (o?.packages.isEmpty ?? true) ? null : () => _run('upgrade'), child: Text('Install updates'))),
                    ])
                  else if (widget.onRequestApproval != null)
                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      SizedBox(width: double.infinity, child: FilledButton.tonalIcon(onPressed: widget.onRequestApproval, icon: Icon(Icons.how_to_reg_rounded), label: Text('Ask for approval to install updates'))),
                      SizedBox(height: 6),
                      Text('Installing updates from the phone needs a second administrator to approve.', style: TextStyle(color: context.c.muted, fontSize: 13)),
                    ])
                  else
                    Notice('Look only: this phone cannot install updates.', color: context.c.muted),
                  if (job != null && job!.id.isNotEmpty) ...[
                    SizedBox(height: 14),
                    if (running) Padding(padding: EdgeInsets.only(bottom: 8), child: LinearProgressIndicator()),
                    Row(children: [
                      Text(running ? 'Working...' : job!.status == 'done' ? 'Finished' : 'Failed (code ${job!.returncode})',
                          style: TextStyle(fontWeight: FontWeight.w600, color: job!.status == 'failed' ? context.c.bad : context.c.ink)),
                    ]),
                    Container(
                      margin: EdgeInsets.only(top: 8), padding: EdgeInsets.all(10), height: 180, width: double.infinity,
                      decoration: BoxDecoration(color: context.c.code, borderRadius: BorderRadius.circular(12)),
                      child: SingleChildScrollView(reverse: true, child: SelectableText(log.join('\n'), style: TextStyle(fontFamily: 'monospace', fontSize: 11, color: context.c.ink))),
                    ),
                  ],
                ])),
                if (o != null && o.packages.isNotEmpty && !running) ...[
                  SectionTitle('Waiting to install'),
                  Panel(
                    padding: EdgeInsets.symmetric(vertical: 4),
                    child: Column(children: [
                      for (var i = 0; i < o.packages.length && i < 40; i++) ...[
                        if (i > 0) Divider(),
                        ListTile(
                          dense: true,
                          leading: Icon(o.packages[i].security ? Icons.shield_rounded : Icons.circle, size: o.packages[i].security ? 18 : 8, color: o.packages[i].security ? context.c.warn : context.c.muted),
                          title: Text(o.packages[i].name, style: TextStyle(color: context.c.ink, fontWeight: FontWeight.w600)),
                          subtitle: Text('${o.packages[i].oldVersion} -> ${o.packages[i].newVersion}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: context.c.muted)),
                        ),
                      ],
                      if (o.packages.length > 40) Padding(padding: EdgeInsets.all(12), child: Text('...and ${o.packages.length - 40} more', style: TextStyle(color: context.c.muted))),
                    ]),
                  ),
                ],
                SectionTitle('Restart'),
                Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    IconBadge(needsRestart ? Icons.restart_alt_rounded : Icons.check_circle_rounded, needsRestart ? context.c.warn : context.c.ok, size: 48),
                    SizedBox(width: 14),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(needsRestart ? 'A restart is needed' : 'No restart needed', style: TextStyle(color: context.c.ink, fontSize: 17, fontWeight: FontWeight.w700)),
                      if (needsRestart && rb != null && (rb!.days != null || rb!.packages.isNotEmpty))
                        Text('${rb!.days != null ? 'For ${rb!.days} days' : ''}${rb!.days != null && rb!.packages.isNotEmpty ? ': ' : ''}${rb!.packages.take(3).join(', ')}',
                            maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: context.c.muted, fontSize: 13)),
                      if (rb?.kernelBehind == true) Text('The running kernel is older than the installed one.', style: TextStyle(color: context.c.muted, fontSize: 13)),
                    ])),
                  ]),
                  if (scheduleError != null) Padding(padding: EdgeInsets.only(top: 12), child: Notice(scheduleError!)),
                  if (s != null && s.scheduled && s.epoch != null) ...[
                    SizedBox(height: 14),
                    Container(
                      padding: EdgeInsets.all(14),
                      decoration: BoxDecoration(color: Palette.tint(context.c.brand), borderRadius: BorderRadius.circular(14)),
                      child: Row(children: [
                        Icon(Icons.schedule_rounded, color: context.c.brand),
                        SizedBox(width: 12),
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('Booked for ${formatWhen(DateTime.fromMillisecondsSinceEpoch(s.epoch! * 1000))}', style: TextStyle(color: context.c.ink, fontWeight: FontWeight.w700)),
                          Text(s.mode == 'reboot' ? "In your phone's time" : 'A ${s.mode} is booked from the web panel', style: TextStyle(color: context.c.muted, fontSize: 12.5)),
                        ])),
                        if (widget.canScheduleRestart && s.mode == 'reboot') TextButton(onPressed: busy ? null : _cancel, child: Text('Cancel')),
                      ]),
                    ),
                  ] else if (widget.canScheduleRestart && s != null) ...[
                    SizedBox(height: 14),
                    Text('Schedule a restart', style: TextStyle(color: context.c.muted, fontSize: 13, fontWeight: FontWeight.w600)),
                    SizedBox(height: 8),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      ActionChip(label: Text('In 30 min'), onPressed: busy ? null : () => _book(DateTime.now().add(Duration(minutes: 30)))),
                      ActionChip(label: Text('In 1 hour'), onPressed: busy ? null : () => _book(DateTime.now().add(Duration(hours: 1)))),
                      ActionChip(label: Text('At 03:00'), onPressed: busy ? null : () => _book(nextAtHour(DateTime.now(), 3))),
                      ActionChip(avatar: Icon(Icons.edit_calendar_rounded, size: 18), label: Text('Pick a time'), onPressed: busy ? null : _pick),
                    ]),
                  ],
                ])),
              ]),
            ),
    );
  }
}
