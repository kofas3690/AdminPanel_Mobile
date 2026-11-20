import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'approvals_page.dart';
import 'backups_page.dart';
import 'records_page.dart';
import 'confirm.dart';
import 'fleet_page.dart';
import 'health.dart';
import 'maintenance.dart';
import 'maintenance_page.dart';
import 'models.dart';
import 'notifications_page.dart';
import 'performance_page.dart';
import 'profiles.dart';
import 'safety.dart';
import 'safety_page.dart';
import 'servers.dart';
import 'servers_page.dart';
import 'services_page.dart';
import 'ui.dart';
import 'updates_page.dart';
import 'version.dart';

class DashboardPage extends StatefulWidget {
  final ServerProfile profile;
  final ServerManager manager;
  final Safety safety;
  final ThemeMode mode;
  final Future<void> Function(ThemeMode) onMode;
  const DashboardPage({super.key, required this.profile, required this.manager, required this.safety, required this.mode, required this.onMode});
  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  Summary? s;
  Capabilities? caps;
  NotifyCounts? counts;
  String? error;
  Timer? timer;
  late final PanelClient client; // this server only; closed with the page, so switching servers leaves nothing running
  bool _synced = false;

  Pairing get _pairing => widget.profile.pairing;

  /// Everything the confirmation sheet needs about this server. The hostname is what the panel itself reports (not the nickname),
  /// and `fresh` asks the panel for the current rights at the last moment.
  Guard get _guard => Guard(
        safety: widget.safety,
        serverName: widget.profile.name,
        hostname: (s?.hostname.isNotEmpty ?? false) ? s!.hostname : widget.profile.name,
        fresh: () async {
          try {
            final c = await client.capabilities();
            if (mounted) setState(() => caps = c);
            return c;
          } catch (_) {
            return null;
          }
        },
      );
  Future<void> _revoked() => widget.manager.revoke(widget.profile.id); // 401: only this server loses its sign-in

  @override
  void initState() {
    super.initState();
    client = PanelClient(_pairing.host, _pairing.fingerprint, token: _pairing.token);
    _load();
    timer = Timer.periodic(Duration(seconds: 15), (_) => _load());
  }

  @override
  void dispose() { timer?.cancel(); client.close(); super.dispose(); }

  Future<void> _loadCaps() async {
    try {
      final c = await client.capabilities();
      if (mounted) setState(() => caps = c);
    } on ApiError catch (e) {
      if (e.unauthorised) { await _revoked(); return; }
      if (e.oldPanel && mounted) setState(() => caps = Capabilities.legacy(role: _pairing.role, readOnly: _pairing.readOnly));
      // any other failure: try again on the next refresh; until then nothing can be changed
    }
  }

  bool get _canMaintenance => (caps?.feature('maintenance') ?? false) && (caps?.view ?? false);
  bool get _canDependents => caps?.feature('service_dependents') ?? false;
  MaintOverview? maint; // only for the banner; any failure just means no banner

  Future<void> _loadMaint() async {
    if (!_canMaintenance) return;
    try {
      final m = await client.maintenance();
      if (mounted) setState(() => maint = m);
    } catch (_) {
      // the banner is a convenience: never an error on the dashboard
    }
  }

  void _openMaintenance() => Navigator.push(context, MaterialPageRoute(builder: (_) => MaintenancePage(
        client: client, serverName: widget.profile.name, canManage: caps?.maintenance ?? false, guard: _guard,
        onRevoked: _revoked, onChanged: _loadMaint)));

  bool get _canApprovals => (caps?.feature('approvals') ?? false) && ((caps?.approvalRequest ?? false) || (caps?.approvalDecide ?? false));
  int? approvalsWaiting; // pending requests this phone could act on (the tile only; a failure just hides the number)

  Future<void> _loadApprovals() async {
    if (!_canApprovals) return;
    try {
      final o = await client.approvals();
      if (mounted) setState(() => approvalsWaiting = o.pending.length);
    } catch (_) {
      // a convenience: never an error on the dashboard
    }
  }

  void _openApprovals([String? initial]) => Navigator.push(context, MaterialPageRoute(builder: (_) => ApprovalsPage(
        client: client, serverName: widget.profile.name, guard: _guard, canRequest: caps?.approvalRequest ?? false, canDecide: caps?.approvalDecide ?? false,
        initialRequest: initial, onRevoked: _revoked, onChanged: _loadApprovals)));

  bool get _canRecords => (caps?.feature('audit') ?? false) && (caps?.auditView ?? false);
  void _openRecords() => Navigator.push(context, MaterialPageRoute(builder: (_) => RecordsPage(client: client, serverName: widget.profile.name, onRevoked: _revoked)));

  Widget _healthPanel(Summary d) {
    final h = healthScore(d);
    final col = h.level == 'ok' ? context.c.ok : h.level == 'warning' ? context.c.warn : context.c.bad;
    return Panel(child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      IconBadge(Icons.favorite_rounded, col, size: 40),
      const SizedBox(width: 12),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Health', style: TextStyle(color: context.c.ink, fontWeight: FontWeight.w800, fontSize: 15)),
        const SizedBox(height: 2),
        Text(h.reasons.isEmpty ? 'Nothing needs attention.' : h.reasons.take(3).join('. '), style: TextStyle(color: context.c.muted, fontSize: 13)),
      ])),
      const SizedBox(width: 8),
      Pill('${h.score} ${h.word}', col),
    ]));
  }

  bool get _canHistory => (caps?.feature('metrics_history') ?? false) && (caps?.view ?? false);
  bool get _canBackups => (caps?.feature('backups') ?? false) && (caps?.view ?? false);
  bool get _canAlerts => (caps?.feature('notifications') ?? false) && (caps?.view ?? false);

  Future<void> _loadCounts() async {
    if (!_canAlerts) return;
    try {
      final c = await client.unreadCount();
      if (mounted) setState(() => counts = c);
      await widget.manager.store.saveSeenEvent(widget.profile.id, c.latestSeq);   // you are looking at the app: the background check need not repeat these
      if (!_synced) {
        _synced = true; // once per visit: make the "alerts while closed" flag match what the panel has registered (also adopts a 0.7 registration)
        final d = await client.myDevice();
        if (d.registered != widget.profile.alerts) await widget.manager.setAlerts(widget.profile.id, d.registered);
      }
    } on ApiError catch (e) {
      if (e.unauthorised) await _revoked();
    }
  }

  void _openBackups() => Navigator.push(context, MaterialPageRoute(builder: (_) => BackupsPage(
        client: client, serverName: widget.profile.name, canRun: caps?.backupRun ?? false, guard: _guard, onRevoked: _revoked,
        onRequestApproval: (caps?.approvalNeededBackup ?? false) && (caps?.approvalRequest ?? false) && (caps?.feature('approvals') ?? false) ? () => _openApprovals('backup_run') : null)));

  void _openPerformance([String? metric]) => Navigator.push(context, MaterialPageRoute(builder: (_) => PerformancePage(
        client: client, serverId: widget.profile.id, serverName: widget.profile.name, cache: widget.manager.cache,
        onRevoked: _revoked, initialMetric: metric == null || metric.isEmpty ? null : metric)));

  /// An alert opened from the list: go to the screen it is about (the panel checks the rights again on every action).
  void _openEvent(AppEvent e) {
    switch (e.screen) {
      case 'service':
        Navigator.push(context, MaterialPageRoute(builder: (_) => ServicesPage(client: client, canChange: _canServices, guard: _guard, dependents: _canDependents, initialQuery: '${e.params['name'] ?? e.targetName ?? ''}')));
      case 'performance':
        if (_canHistory) _openPerformance('${e.params['metric'] ?? ''}');
      case 'backups':
        if (_canBackups) _openBackups();
      case 'maintenance':
        if (_canMaintenance) _openMaintenance();
      case 'approvals':
        if (_canApprovals) _openApprovals();
      case 'audit':
        if (_canRecords) _openRecords();
      case 'updates':
        Navigator.push(context, MaterialPageRoute(builder: (_) => UpdatesPage(client: client, canRunUpdates: _canRunUpdates, canScheduleRestart: _canScheduleRestart, guard: _guard, onRequestApproval: _updatesApproval)));
      default:
        showModalBottomSheet<void>(context: context, showDragHandle: true, builder: (_) => Padding(
          padding: EdgeInsets.fromLTRB(20, 4, 20, 28),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(e.title, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            SizedBox(height: 6),
            Text(severityWord(e.severity), style: TextStyle(fontWeight: FontWeight.w600)),
            if (e.detail.isNotEmpty) Padding(padding: EdgeInsets.only(top: 10), child: Text(e.detail)),
          ]),
        ));
    }
  }

  Future<void> _load() async {
    if (caps == null) await _loadCaps();
    await _loadCounts();
    unawaited(_loadMaint());
    unawaited(_loadApprovals());
    try {
      final r = await client.summary();
      final c = caps;
      final tooOld = c != null && !versionAtLeast(appVersion, c.minAppVersion);
      if (mounted) setState(() { s = r; error = tooOld ? 'This panel needs AdminPanel Mobile ${c.minAppVersion} or newer. Update the app.' : null; });
      await widget.manager.setStatus(widget.profile.id, statusFor(r), hostname: r.hostname);
    } on ApiError catch (e) {
      if (e.unauthorised) { await _revoked(); return; }   // revoked, expired or person removed
      if (mounted) setState(() => error = e.message);
      if (e.status == 0) await widget.manager.setStatus(widget.profile.id, 'offline');
    }
  }

  Future<void> _signOut() async {
    final ok = await confirmAction(context, _guard, ConfirmSpec(
      title: 'Unpair ${widget.profile.name}?', action: 'Unpair', destructive: true,
      authReason: 'Unpair ${widget.profile.name}',
      impacts: const [
        'This phone is removed from that panel and its sign-in is deleted from the phone.',
        'Your other servers are not affected.',
        'To use this server again you pair it again with a new code.',
      ],
    ));
    if (!ok || !mounted) return;
    try { await client.unpair(); } on ApiError catch (_) {}   // best effort; this phone forgets the server either way
    await widget.manager.remove(widget.profile.id);
  }

  Widget _themeRow(String label, ThemeMode m) => Row(children: [
        SizedBox(width: 28, child: widget.mode == m ? const Icon(Icons.check, size: 18) : null),
        Text('Theme: $label'),
      ]);

  // Until the panel has answered, nothing can be changed (the safe default).
  bool get _canBackupRun => caps?.backupRun ?? false;
  bool get _canServices => caps?.serviceActions ?? false;
  VoidCallback? get _updatesApproval => (caps?.approvalNeededUpdates ?? false) && (caps?.approvalRequest ?? false) && (caps?.feature('approvals') ?? false) ? () => _openApprovals('updates_install') : null;
  bool get _canRunUpdates => caps?.updatesRun ?? false;
  bool get _canScheduleRestart => caps?.restartSchedule ?? false;

  Widget _status(Summary d) {
    final IconData icon;
    final Color color;
    final String title;
    String? sub;
    if (d.critical > 0) {
      icon = Icons.error_rounded; color = context.c.bad;
      title = d.critical == 1 ? '1 critical alert' : '${d.critical} critical alerts';
      if (d.warning > 0) sub = '${d.warning} more warnings';
    } else if (d.warning > 0) {
      icon = Icons.warning_amber_rounded; color = context.c.warn;
      title = d.warning == 1 ? '1 warning' : '${d.warning} warnings';
    } else if (!d.alertsKnown) {
      icon = Icons.help_outline_rounded; color = context.c.muted; title = 'Alerts unavailable';
    } else {
      icon = Icons.check_circle_rounded; color = context.c.ok; title = 'All systems normal';
    }
    if (d.rebootRequired) sub = sub == null ? 'A restart is needed' : '$sub - a restart is needed';
    return Panel(
      child: Row(children: [
        IconBadge(icon, color, size: 48),
        SizedBox(width: 14),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: TextStyle(color: context.c.ink, fontSize: 17, fontWeight: FontWeight.w700)),
          if (sub != null) Padding(padding: EdgeInsets.only(top: 2), child: Text(sub, style: TextStyle(color: context.c.muted, fontSize: 13))),
        ])),
      ]),
    );
  }

  String? _caption(Usage? u) => u == null || u.total <= 0 ? null : '${formatBytes(u.used)} of ${formatBytes(u.total)}';

  @override
  Widget build(BuildContext context) {
    final d = s;
    return Scaffold(
      appBar: AppBar(
        title: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => showServerPicker(context, widget.manager),
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: 6),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(widget.profile.iconData, color: widget.profile.tint, size: 22),
              SizedBox(width: 8),
              Flexible(child: Text(widget.profile.name, overflow: TextOverflow.ellipsis)),
              const Icon(Icons.arrow_drop_down_rounded),
            ]),
          ),
        ),
        actions: [
          if (_canAlerts)
            IconButton(
              tooltip: 'Alerts',
              icon: Badge(
                isLabelVisible: (counts?.unread ?? 0) > 0,
                label: Text('${counts?.unread ?? 0}'),
                backgroundColor: (counts?.unreadCritical ?? 0) > 0 ? context.c.bad : context.c.brand,
                child: const Icon(Icons.notifications_rounded),
              ),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => NotificationsPage(
                client: client, onForget: _revoked, onOpen: _openEvent, onCountsChanged: _loadCounts,
                onAlerts: (on) => widget.manager.setAlerts(widget.profile.id, on),
              ))),
            ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert),
            onSelected: (v) {
              if (v == 'out') {
                _signOut();
              } else if (v == 'safety') {
                Navigator.push(context, MaterialPageRoute(builder: (_) => SafetyPage(safety: widget.safety)));
              } else if (v == 'fleet') {
                Navigator.push(context, MaterialPageRoute(builder: (_) => FleetPage(manager: widget.manager)));
              } else if (v == 'servers') {
                Navigator.push(context, MaterialPageRoute(builder: (_) => ManageServersPage(manager: widget.manager)));
              } else {
                widget.onMode(v == 'dark' ? ThemeMode.dark : v == 'light' ? ThemeMode.light : ThemeMode.system);
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 'system', child: _themeRow('Match phone', ThemeMode.system)),
              PopupMenuItem(value: 'light', child: _themeRow('Light', ThemeMode.light)),
              PopupMenuItem(value: 'dark', child: _themeRow('Dark', ThemeMode.dark)),
              const PopupMenuDivider(),
              if (widget.manager.servers.length > 1) const PopupMenuItem(value: 'fleet', child: Text('Fleet overview')),
              const PopupMenuItem(value: 'servers', child: Text('Manage servers')),
              const PopupMenuItem(value: 'safety', child: Text('Safety settings')),
              const PopupMenuItem(value: 'out', child: Text('Unpair this server')),
            ],
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: EdgeInsets.fromLTRB(16, 4, 16, 28), children: [
          if (error != null) Padding(padding: EdgeInsets.only(bottom: 12), child: Notice(error!)),
          if (d == null && error == null) Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator())),
          if (d != null) ...[
            Padding(
              padding: EdgeInsets.fromLTRB(4, 0, 4, 14),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(d.hostname, style: TextStyle(color: context.c.ink, fontSize: 26, fontWeight: FontWeight.w800)),
                  SizedBox(height: 2),
                  Text('${d.os}${d.os.isEmpty ? '' : '  -  '}up ${formatUptime(d.uptime)}', style: TextStyle(color: context.c.muted, fontSize: 13.5)),
                ])),
                SizedBox(width: 8),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Pill(d.readOnly ? 'Look only' : d.role.isEmpty ? 'phone' : d.role, d.readOnly ? context.c.muted : context.c.brand),
                  SizedBox(height: 4),
                  Text(_pairing.user, style: TextStyle(color: context.c.muted, fontSize: 12)),
                ]),
              ]),
            ),
            _status(d),
            SizedBox(height: 12),
            Panel(
              padding: EdgeInsets.symmetric(horizontal: 8, vertical: 18),
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Ring(percent: d.cpu, label: 'CPU'),
                Ring(percent: d.mem?.percent, label: 'Memory', caption: _caption(d.mem)),
                Ring(percent: d.disk?.percent, label: 'Disk', caption: _caption(d.disk)),
              ]),
            ),
            SizedBox(height: 12),
            _healthPanel(d),
            if (maint?.active != null) ...[
              InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: _openMaintenance,
                child: Panel(child: Row(children: [
                  IconBadge(Icons.construction_rounded, context.c.warn, size: 40),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Maintenance in progress', style: TextStyle(color: context.c.ink, fontWeight: FontWeight.w800)),
                    Text(maint!.muting ? 'New alerts are being held. Tap for details.' : 'Tap for details.', style: TextStyle(color: context.c.muted, fontSize: 13)),
                  ])),
                  Icon(Icons.chevron_right_rounded, color: context.c.muted),
                ])),
              ),
              SizedBox(height: 12),
            ],
            SectionTitle('Manage'),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: ActionTile(
                icon: Icons.dns_rounded, color: context.c.brand, title: 'Services',
                subtitle: _canServices ? 'Logs, start, stop, restart' : 'Status and logs',
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ServicesPage(client: client, canChange: _canServices, guard: _guard, dependents: _canDependents))),
              )),
              SizedBox(width: 12),
              Expanded(child: ActionTile(
                icon: Icons.system_update_alt_rounded, color: d.rebootRequired ? context.c.warn : context.c.ok, title: 'Updates',
                subtitle: d.rebootRequired ? 'A restart is needed' : 'Install updates, schedule a restart',
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => UpdatesPage(client: client, canRunUpdates: _canRunUpdates, canScheduleRestart: _canScheduleRestart, guard: _guard, onRequestApproval: _updatesApproval))),
              )),
            ]),
            if (_canHistory || _canBackups) ...[
              SizedBox(height: 12),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: _canHistory
                    ? ActionTile(
                        icon: Icons.show_chart_rounded, color: const Color(0xFF7C3AED), title: 'Performance',
                        subtitle: 'CPU, memory, disk and load over time',
                        onTap: _openPerformance,
                      )
                    : const SizedBox.shrink()),
                SizedBox(width: 12),
                Expanded(child: _canBackups
                    ? ActionTile(
                        icon: Icons.backup_rounded,
                        color: (d.backupLine ?? '').contains('FAILED') ? context.c.bad : context.c.brand,
                        title: 'Backups',
                        subtitle: d.backupLine ?? (_canBackupRun ? 'History, back up now' : 'Status and history'),
                        onTap: _openBackups,
                      )
                    : const SizedBox.shrink()),
              ]),
            ],
            if (_canMaintenance || _canRecords) ...[
              SizedBox(height: 12),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: !_canMaintenance ? const SizedBox.shrink() : ActionTile(
                  icon: Icons.construction_rounded, color: context.c.warn, title: 'Maintenance',
                  subtitle: maint?.active != null ? 'In progress' : (caps?.maintenance ?? false) ? 'Plan work, hold alerts' : 'Planned work',
                  onTap: _openMaintenance,
                )),
                SizedBox(width: 12),
                SizedBox(width: 12),
                Expanded(child: _canRecords
                    ? ActionTile(
                        icon: Icons.fact_check_outlined, color: context.c.brand, title: 'Records',
                        subtitle: 'Audit log, incident timeline',
                        onTap: _openRecords,
                      )
                    : const SizedBox.shrink()),
              ]),
            ],
            if (_canApprovals) ...[
              SizedBox(height: 12),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: ActionTile(
                  icon: Icons.how_to_reg_rounded, color: (approvalsWaiting ?? 0) > 0 ? context.c.warn : context.c.brand, title: 'Approvals',
                  subtitle: (approvalsWaiting ?? 0) > 0 ? '$approvalsWaiting waiting' : 'Two people must agree',
                  onTap: _openApprovals,
                )),
                SizedBox(width: 12),
                const Expanded(child: SizedBox.shrink()),
              ]),
            ],
            if (d.backupLine != null && !_canBackups) ...[
              SizedBox(height: 12),
              Panel(child: Row(children: [
                IconBadge(Icons.backup_rounded, d.backupLine!.contains('FAILED') ? context.c.bad : context.c.brand),
                SizedBox(width: 14),
                Expanded(child: Text(d.backupLine!, style: TextStyle(color: context.c.ink, fontSize: 15, fontWeight: FontWeight.w600))),
              ])),
            ],
            if (d.alerts.isNotEmpty) ...[
              SectionTitle('Needs attention'),
              Panel(
                padding: EdgeInsets.symmetric(vertical: 4),
                child: Column(children: [
                  for (var i = 0; i < d.alerts.length; i++) ...[
                    if (i > 0) Divider(),
                    ListTile(
                      dense: true,
                      leading: Icon(Icons.circle, size: 12, color: d.alerts[i].severity == 'critical' ? context.c.bad : context.c.warn),
                      title: Text(d.alerts[i].title, style: TextStyle(color: context.c.ink, fontWeight: FontWeight.w600)),
                      subtitle: d.alerts[i].detail.isEmpty ? null : Text(d.alerts[i].detail, style: TextStyle(color: context.c.muted)),
                    ),
                  ],
                ]),
              ),
            ],
          ],
        ]),
      ),
    );
  }
}
