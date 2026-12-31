import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'approvals_page.dart';
import 'power_page.dart';
import 'distro.dart';
import 'presets_page.dart';
import 'widget_page.dart';
import 'push_page.dart';
import 'temp_access_page.dart';
import 'backups_page.dart';
import 'offsite_page.dart';
import 'records_page.dart';
import 'confirm.dart';
import 'fleet_page.dart';
import 'freespace_page.dart';
import 'clock.dart' show isClockEvent;
import 'clock_page.dart';
import 'clock_skew.dart';
import 'signin.dart';
import 'cert_proof.dart';
import 'panel_port.dart';
import 'signin_known.dart';
import 'weekly_report.dart';
import 'backups.dart' show newIdempotencyKey;
import 'uptime_page.dart';
import 'hangguard_page.dart';
import 'files_login.dart';
import 'files_page.dart';
import 'setup.dart';
import 'tips.dart';
import 'journal_page.dart';
import 'health.dart';
import 'health_page.dart';
import 'home_look.dart';
import 'more_page.dart';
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
import 'vpn_page.dart';
import 'packages_page.dart';
import 'snippets_page.dart';
import 'disks_page.dart';
import 'containers_page.dart';
import 'stacks_page.dart';
import 'templates_page.dart';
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
  DistroInfo? distro;      // the server's logo and name, loaded once
  NotifyCounts? counts;
  String? error;
  Timer? timer;
  late final PanelClient client; // this server only; closed with the page, so switching servers leaves nothing running
  bool _synced = false;
  int tab = 0; // 0 Home, 1 Services, 2 Alerts, 3 Backups, 4 More
  bool paused = false; // Overview refresh switched off by the person
  DateTime? lastOk; // when the summary last arrived
  double? _skew; // 0.75.2: seconds the server's clock is behind this phone's (negative: ahead), from the last summary
  bool _skewHidden = false; // Not now: hidden until the app is opened again
  bool _settingClock = false;
  int? _moveTried; // 0.75.4: the new port this page already tried (once per opening, so a port it cannot reach is not tried every 5 s)
  int? _moveFailedPort, _moveFailedUntil;
  bool _certTried = false, _certUnproved = false; // 0.75.6: a new certificate was asked for its proof (once per opening), and none came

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
    timer = Timer.periodic(Duration(seconds: 5), (_) { if (!paused && tab == 0) _load(); });
  }

  @override
  void dispose() { timer?.cancel(); client.close(); super.dispose(); }

  /// The logo is decoration: any failure just means the screen shows no logo.
  Future<void> _loadDistro() async {
    try {
      final d = await client.distro();
      if (d != null && mounted) setState(() => distro = d);
    } catch (_) {}
  }

  Future<void> _loadCaps() async {
    try {
      final c = await client.capabilities();
      if (mounted) setState(() => caps = c);
      if (distro == null && c.feature('distro')) unawaited(_loadDistro());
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
        client: client, serverName: widget.profile.name, canManage: caps?.maintenance ?? false,
        canAuto: caps?.feature('maintenance_auto') ?? false, guard: _guard, onRevoked: _revoked, onChanged: _loadMaint)));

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
        initialRequest: initial, onRevoked: _revoked, onChanged: _loadApprovals, withPower: caps?.feature('power') ?? false)));

  bool get _canPower => (caps?.feature('power') ?? false) && (caps?.view ?? false);   // panel 6.93.0: what this phone may do is on the page
  void _openPower() => Navigator.push(context, MaterialPageRoute(builder: (_) => PowerPage(
      client: client, serverName: widget.profile.name, guard: _guard, onRevoked: _revoked,
      onAskApproval: _canApprovals && (caps?.approvalRequest ?? false) ? (a) => _openApprovals(a) : null)));

  bool get _canFreeSpace => caps?.feature('freespace') ?? false;
  void _openFreeSpace() => Navigator.push(context, MaterialPageRoute(builder: (_) => FreeSpacePage(
      client: client, serverName: widget.profile.name, onRevoked: _revoked, onHistory: _canHistory ? () => _openPerformance('disk') : null,
      guard: _guard, canClean: (caps?.freespaceClean ?? false) && (caps?.feature('freespace_clean') ?? false),   // 0.75.8
      forecast: caps?.feature('freespace_forecast') ?? false)));   // 0.76.11
  bool get _canPackages => (caps?.feature('packages') ?? false) && (caps?.view ?? false);
  bool get _canDisks => (caps?.feature('disk_health') ?? false) && (caps?.view ?? false);
  bool get _canClock => (caps?.feature('clock') ?? false) && (caps?.view ?? false);
  void _openClock() => Navigator.push(context, MaterialPageRoute(builder: (_) => ClockPage(
      client: client, serverName: widget.profile.name, canFix: caps?.clockFix ?? false,
      canServers: (caps?.clockServers ?? false) && (caps?.feature('clock_servers') ?? false), guard: _guard, onRevoked: _revoked)));
  bool get _canUptime => (caps?.feature('uptime') ?? false) && (caps?.view ?? false); // panel 7.9.42
  void _openUptime([String? id]) => Navigator.push(context, MaterialPageRoute(builder: (_) => UptimePage(
      client: client, serverName: widget.profile.name, canManage: caps?.uptimeManage ?? false, guard: _guard, onRevoked: _revoked, openId: id,
      hasJournal: _canJournal, hasMaint: caps?.feature('uptime_maintenance') ?? false)));
  bool get _canJournal => (caps?.feature('journal') ?? false) && (caps?.view ?? false); // panel 7.9.46
  bool get _canHangGuard => (caps?.feature('hangguard') ?? false) && (caps?.view ?? false); // panel 7.9.57
  void _openHangGuard() => Navigator.push(context, MaterialPageRoute(builder: (_) => HangGuardPage(
      client: client, serverName: widget.profile.name, canManage: caps?.hangguardManage ?? false, canLogs: _canJournal, guard: _guard, onRevoked: _revoked)));
  bool get _canFiles => (caps?.feature('files') ?? false) && (caps?.files ?? false); // panel 7.9.129: administrators on a full phone, when switched on
  void _openFiles() => Navigator.push(context, MaterialPageRoute(builder: (_) => FilesPage(
      client: client, serverName: widget.profile.name, guard: _guard, onRevoked: _revoked,
      login: FilesLogin(store: widget.manager.store, safety: widget.safety, serverId: widget.profile.id))));
  void _openJournal() => Navigator.push(context, MaterialPageRoute(builder: (_) => JournalPage(
      client: client, serverName: widget.profile.name, onRevoked: _revoked)));
  bool get _canContainers => (caps?.feature('containers') ?? false) && (caps?.view ?? false);
  void _openContainers([String? name]) => Navigator.push(context, MaterialPageRoute(builder: (_) => ContainersPage(openName: name,
      client: client, serverName: widget.profile.name, canAct: caps?.containerActions ?? false, guard: _guard, onRevoked: _revoked, canBackups: _canCBackups,
      hasHistory: caps?.feature('container_history') ?? false,
      canSchedule: (caps?.feature('container_schedule') ?? false) && (caps?.containerSchedule ?? false),
      canLimits: (caps?.feature('container_joblimits') ?? false) && (caps?.containerSchedule ?? false),
      canRecreate: (caps?.feature('container_recreate') ?? false) && (caps?.containerRecreate ?? false),
      hasVersions: (caps?.feature('container_versions') ?? false) && (caps?.containerRecreate ?? false),
      hasRuns: caps?.feature('container_runs') ?? false,
      hasUpdateAll: caps?.feature('container_update_all') ?? false,
      canUpdateAll: (caps?.feature('container_update_all') ?? false) && (caps?.containerUpdateAll ?? false))));
  bool get _canOffsite => (caps?.feature('offsite') ?? false) && (caps?.offsite ?? false);   // panel 7.0.0: administrators on a full phone
  bool get _canCBackups => (caps?.feature('container_backups') ?? false) && (caps?.containerBackups ?? false);   // panel 6.95.0: administrators on a full phone
  bool get _canStacks => (caps?.feature('stacks') ?? false) && (caps?.stacksView ?? false);   // panel 6.89.0: administrators on a full phone
  void _openStacks() => Navigator.push(context, MaterialPageRoute(builder: (_) => StacksPage(
      client: client, serverName: widget.profile.name, canAct: caps?.stackActions ?? false, canActContainers: caps?.containerActions ?? false,
      guard: _guard, onRevoked: _revoked, canBackups: _canCBackups)));
  bool get _canTemplates => (caps?.feature('templates') ?? false) && (caps?.templates ?? false);   // panel 6.90.0: administrators on a full phone
  void _openTemplates() => Navigator.push(context, MaterialPageRoute(builder: (_) => TemplatesPage(
      client: client, serverName: widget.profile.name, canActContainers: caps?.containerActions ?? false, guard: _guard, onRevoked: _revoked,
      hub: caps?.feature('app_store') ?? false,
      openContainer: (caps?.feature('store_installed') ?? false) ? _openContainerPage : null,
      updateAll: (caps?.feature('store_update_all') ?? false) && (caps?.containerRecreate ?? false))));
  // 0.76.24: a container's page from the app store's Installed tab, with what this phone may do there
  void _openContainerPage(BuildContext ctx, String id) => Navigator.push(ctx, MaterialPageRoute(builder: (_) => ContainerPage(
      client: client, serverName: widget.profile.name, id: id, canAct: caps?.containerActions ?? false, guard: _guard, onRevoked: _revoked, canBackups: _canCBackups,
      hasHistory: caps?.feature('container_history') ?? false,
      canSchedule: (caps?.feature('container_schedule') ?? false) && (caps?.containerSchedule ?? false),
      canLimits: (caps?.feature('container_joblimits') ?? false) && (caps?.containerSchedule ?? false),
      canRecreate: (caps?.feature('container_recreate') ?? false) && (caps?.containerRecreate ?? false),
      hasRuns: caps?.feature('container_runs') ?? false,
      hasVersions: (caps?.feature('container_versions') ?? false) && (caps?.containerRecreate ?? false))));
  void _openDisks() => Navigator.push(context, MaterialPageRoute(builder: (_) => DisksPage(client: client, serverName: widget.profile.name, onRevoked: _revoked)));
  bool get _canSnippets => (caps?.feature('snippets') ?? false) && (caps?.snippets ?? false);
  void _openSnippets() => Navigator.push(context, MaterialPageRoute(builder: (_) => SnippetsPage(client: client, serverName: widget.profile.name, onRevoked: _revoked)));
  void _openPackages() => Navigator.push(context, MaterialPageRoute(builder: (_) => PackagesPage(
      client: client, serverName: widget.profile.name, canChange: caps?.packagesChange ?? false, guard: _guard, onRevoked: _revoked)));
  bool get _canVpn => (caps?.feature('vpn') ?? false) && (caps?.view ?? false);
  void _openVpn() => Navigator.push(context, MaterialPageRoute(builder: (_) => VpnPage(client: client, serverName: widget.profile.name, onRevoked: _revoked)));
  bool get _canPresets => (caps?.feature('presets') ?? false) && (caps?.presetsRun ?? false);
  void _openPresets() => Navigator.push(context, MaterialPageRoute(builder: (_) => PresetsPage(client: client, serverName: widget.profile.name, guard: _guard, onRevoked: _revoked)));

  bool get _canPush => (caps?.feature('push') ?? false) && (caps?.pushInfo ?? false);
  void _openPush() => Navigator.push(context, MaterialPageRoute(builder: (_) => PushPage(client: client, serverName: widget.profile.name, onRevoked: _revoked)));

  bool get _canTemp => (caps?.feature('temp_access') ?? false) && (caps?.tempAccess ?? false);
  void _openTemp() => Navigator.push(context, MaterialPageRoute(builder: (_) => TempAccessPage(
        client: client, serverName: widget.profile.name, hostHint: _pairing.host, guard: _guard, onRevoked: _revoked)));

  bool get _canRecords => (caps?.feature('audit') ?? false) && (caps?.auditView ?? false);
  void _openRecords() => Navigator.push(context, MaterialPageRoute(builder: (_) => RecordsPage(client: client, serverName: widget.profile.name, onRevoked: _revoked)));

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
        client: client, serverName: widget.profile.name, canRun: caps?.backupRun ?? false, canRestore: (caps?.restore ?? false) && (caps?.feature('restore') ?? false), canCheck: (caps?.backupRun ?? false) && (caps?.feature('backup_check') ?? false), canDelete: (caps?.backupDelete ?? false) && (caps?.feature('backup_delete') ?? false), canOffsite: _canOffsite, guard: _guard, onRevoked: _revoked,
        onRequestApproval: (caps?.approvalNeededBackup ?? false) && (caps?.approvalRequest ?? false) && (caps?.feature('approvals') ?? false) ? () => _openApprovals('backup_run') : null)));

  void _openOffsite() => Navigator.push(context, MaterialPageRoute(builder: (_) => OffsitePage(
        client: client, serverName: widget.profile.name, guard: _guard, onRevoked: _revoked)));

  void _openPerformance([String? metric]) => Navigator.push(context, MaterialPageRoute(builder: (_) => PerformancePage(
        client: client, serverId: widget.profile.id, serverName: widget.profile.name, cache: widget.manager.cache,
        onRevoked: _revoked, initialMetric: metric == null || metric.isEmpty ? null : metric,
        dashboard: caps?.feature('metrics_dashboard') ?? false, containers: caps?.feature('metrics_containers') ?? false)));

  /// A setup item's screen (panel 7.9.66). Returns false when the app has no screen for it here, or this account may not open it.
  bool _openSetupScreen(String screen) {
    switch (screen) {
      case 'backups':
        if (!_canBackups) return false;
        _openBackups();
      case 'hangguard':
        if (!_canHangGuard) return false;
        _openHangGuard();
      case 'uptime':
        if (!_canUptime) return false;
        _openUptime();
      case 'vpn':
        if (!_canVpn) return false;
        _openVpn();
      case 'updates':
        Navigator.push(context, MaterialPageRoute(builder: (_) => UpdatesPage(client: client, canRunUpdates: _canRunUpdates, canScheduleRestart: _canScheduleRestart, guard: _guard, onRequestApproval: _updatesApproval)));
      default:
        return false;
    }
    return true;
  }

  /// An alert opened from the list: go to the screen it is about (the panel checks the rights again on every action).
  /// 0.74.3: an item under "Needs attention" opens the screen where it is dealt with, found from the web page the panel
  /// names for it (panel 7.9.70 sends it; see alertScreen). Anything else, or an older panel, opens the Alerts tab.
  void _openAlertItem(AlertItem a) {
    switch (alertScreen(a.link)) {
      case 'disks' when _canDisks: _openDisks();
      case 'freespace' when _canFreeSpace: _openFreeSpace();
      case 'services': setState(() => tab = 1);
      case 'updates': _openUpdates();
      case 'clock' when _canClock: _openClock();
      case 'backups' when _canBackups: setState(() => tab = 3);
      case 'containers' when _canContainers: _openContainers();
      case 'approvals' when _canApprovals: _openApprovals();
      case 'hangguard' when _canHangGuard: _openHangGuard();
      case 'uptime' when _canUptime: _openUptime();
      case 'performance' when _canHistory: _openPerformance();
      default:
        if (_canAlerts) setState(() => tab = 2);
    }
  }

  void _openEvent(AppEvent e) {
    if (e.type == 'disk_high' && _canFreeSpace) { _openFreeSpace(); return; } // a full disk: what could give space back, with the history one tap away
    if (isClockEvent(e.type) && _canClock) { _openClock(); return; } // panel 6.65.0 sends no screen; 6.66.0 sends 'clock'
    switch (e.screen) {
      case 'service':
        Navigator.push(context, MaterialPageRoute(builder: (_) => ServicesPage(client: client, canChange: _canServices, guard: _guard, dependents: _canDependents, memory: caps?.feature('service_memory') ?? false, initialQuery: '${e.params['name'] ?? e.targetName ?? ''}', openUnit: '${e.params['name'] ?? e.targetName ?? ''}')));
      case 'performance':
        if (_canHistory) _openPerformance('${e.params['metric'] ?? ''}');
      case 'backups':
        if (e.type == 'backup_offsite_failed' && _canOffsite) { _openOffsite(); return; } // panel 7.0.0: straight to the copy's results
        if (_canBackups) _openBackups();
      case 'maintenance':
        if (_canMaintenance) _openMaintenance();
      case 'approvals':
        if (_canApprovals) _openApprovals();
      case 'audit':
        if (_canRecords) _openRecords();
      case 'vpn':
        if (_canVpn) _openVpn();
      case 'disks':
        if (_canDisks) _openDisks();
      case 'clock':
        if (_canClock) _openClock();
      case 'hangguard': // panel 7.9.57: the last boot ended without shutting down
        if (_canHangGuard) _openHangGuard();
      case 'uptime': // panel 7.9.42: a monitor is down, or its certificate expires soon; straight to that monitor
        if (_canUptime) _openUptime('${e.params['id'] ?? e.targetName ?? ''}');
      case 'containers': // panel 6.80.0: a container's image has a newer version (6.84.0, 6.88.0: a container in trouble, an automatic update)
        if (_canContainers) _openContainers(e.type == 'container_job_failed' ? e.targetName : null); // panel 7.9.29: straight to the job and its runs
      case 'stacks': // panel 6.89.0
        if (_canStacks) _openStacks();
      case 'signin': // panel 7.9.77: a new sign-in, with Not me
        showAppSheet<void>(context: context, showDragHandle: true, builder: (_) => SigninSheet(
          client: client, event: e, guard: _guard, onRevoked: _revoked,
          mine: (e.targetName ?? '') == _pairing.user, canAny: (caps?.signinEndAny ?? false) && (caps?.feature('signin_alerts') ?? false)));
      case 'signins': // panel 7.9.101: the right password with a wrong code; opens that account's sign-ins and failed attempts
        if (caps?.feature('signin_known') ?? false) {
          Navigator.push(context, MaterialPageRoute(builder: (_) => SigninKnownPage(client: client, serverName: widget.profile.name, onRevoked: _revoked,
              account: passwordKnownAccount(e, me: _pairing.user, canAny: true)))); // only administrators get others' alerts
        } else {
          _openEventText(e);
        }
      case 'fleet': // panel 6.67.0: another server's clock is off
        Navigator.push(context, MaterialPageRoute(builder: (_) => FleetPage(manager: widget.manager, safety: widget.safety)));
      case 'updates':
        Navigator.push(context, MaterialPageRoute(builder: (_) => UpdatesPage(client: client, canRunUpdates: _canRunUpdates, canScheduleRestart: _canScheduleRestart, guard: _guard, onRequestApproval: _updatesApproval)));
      default:
        _openEventText(e);
    }
  }

  /// An alert with no screen of its own (or one this panel cannot open): its words in a sheet.
  void _openEventText(AppEvent e) {
    showAppSheet<void>(context: context, showDragHandle: true, builder: (_) => Padding(
          padding: EdgeInsets.fromLTRB(20, 4, 20, 28),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(e.title, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            SizedBox(height: 6),
            Text(severityWord(e.severity), style: TextStyle(fontWeight: FontWeight.w600)),
            if (e.detail.isNotEmpty) Padding(padding: EdgeInsets.only(top: 10), child: Text(e.detail)),
          ]),
        ));
  }

  Future<void> _load() async {
    if (caps == null) await _loadCaps();
    await _loadCounts();
    unawaited(_loadMaint());
    unawaited(_loadApprovals());
    try {
      final sent = DateTime.now().millisecondsSinceEpoch;
      final r = await client.summary();
      final skew = clockSkew(sent, DateTime.now().millisecondsSinceEpoch, r.serverTime);
      if (mounted) setState(() => _skew = skew);
      if (r.movedPort != null && r.movedPort != _moveTried) unawaited(_followMove(r.movedPort!, r.movedUntil));   // panel 7.9.76
      final c = caps;
      final tooOld = c != null && !versionAtLeast(appVersion, c.minAppVersion);
      if (mounted) setState(() { s = r; lastOk = DateTime.now(); error = tooOld ? 'This panel needs AdminPanel Mobile ${c.minAppVersion} or newer. Update the app.' : null; });
      await widget.manager.setStatus(widget.profile.id, statusFor(r), hostname: r.hostname);
    } on ApiError catch (e) {
      if (e.unauthorised) { await _revoked(); return; }   // revoked, expired or person removed
      if (e.status == 0 && client.certChangedTo != null && !_certTried) { unawaited(_proveCert()); }   // panel 7.9.79
      if (mounted) setState(() => error = e.message);
      if (e.status == 0) await widget.manager.setStatus(widget.profile.id, 'offline');
    }
  }

  /// 0.75.6 (panel 7.9.79): the panel showed another certificate than the one this phone paired with. Ask it to prove
  /// that the new one is its own (cert_proof.dart); with a valid proof, trust it from now on (the page is rebuilt).
  Future<void> _proveCert() async {
    _certTried = true;
    final p = _pairing;
    final fp = await proveNewCertificate(host: p.host, phoneId: p.phoneId, token: p.token);
    if (!mounted) return;
    if (fp == null) { setState(() => _certUnproved = true); return; }
    final messenger = ScaffoldMessenger.maybeOf(context);
    await widget.manager.repin(widget.profile.id, fp);
    messenger?.showSnackBar(SnackBar(content: Text('${widget.profile.name} has a new certificate. It proved it is the same panel, so this phone trusts the new one.')));
  }

  /// 0.75.4 (panel 7.9.76): the panel moved to another port, and this phone reached it on the old one, which keeps
  /// answering for a while. Try the same address with the new port, with the certificate this phone trusts; when the
  /// panel answers there, use it from now on (the page is rebuilt for the new address). Otherwise say so and stay.
  Future<void> _followMove(int port, int? until) async {
    _moveTried = port;
    final p = _pairing;
    final newHost = PairPayload.withPort(p.host, port);
    if (newHost.toLowerCase() == p.host.toLowerCase()) return;
    final c = PanelClient(newHost, p.fingerprint, token: p.token);
    var reached = false;
    try {
      await c.capabilities();
      reached = true;
    } on ApiError catch (e) {
      reached = e.status != 0;   // the panel answered there with the trusted certificate (any answer counts)
    } catch (_) {
    } finally {
      c.close();
    }
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final err = reached ? await widget.manager.moveHost(widget.profile.id, newHost) : 'unreachable';
    if (err == null) {
      messenger?.showSnackBar(SnackBar(content: Text('${widget.profile.name} moved to port $port. This phone uses the new address now.')));
      return;
    }
    if (mounted) setState(() { _moveFailedPort = port; _moveFailedUntil = until; });
  }

  bool get _canSetClock => (caps?.feature('clock_set') ?? false) && (caps?.clockSet ?? false);

  /// 0.75.2 (panel 7.9.74): set the server's clock to this phone's, as the web panel's Fix the clock does with the browser's.
  Future<void> _setClock() async {
    final skew = _skew;
    if (skew == null) return;
    final ok = await confirmAction(context, _guard, ConfirmSpec(
      title: 'Set the clock of ${widget.profile.name} to your phone\'s time?',
      action: 'Fix the clock',
      authReason: 'Set the clock of ${widget.profile.name}',
      needs: (c) => c.clockSet,
      impacts: [
        '${skewSentence(skew)} It moves ${skew > 0 ? 'forward' : 'back'} by about ${skewAmount(skew)}.',
        'Network time is turned on where a time service is installed, and the time is saved to the hardware clock, so it stays right after a restart.',
        'Programs that wait on the clock (timers, sign-in codes) see the jump. Nothing is restarted.',
      ],
    ));
    if (!ok || !mounted) return;
    setState(() => _settingClock = true);
    String msg;
    try {
      final r = await client.setClockFromPhone(DateTime.now().millisecondsSinceEpoch, newIdempotencyKey());
      msg = 'Clock set: moved ${r.offset >= 0 ? 'forward' : 'back'} ${skewAmount(r.offset)}.'
          '${r.ntp == 'on' ? ' Network time is on${r.service.isEmpty ? '' : ' (${r.service})'}.' : ' No time service is installed: install chrony to keep it right.'}'
          '${r.rtc ? ' Saved to the hardware clock.' : ''}';
      if (mounted) setState(() => _skew = null);
    } on ApiError catch (e) {
      if (e.unauthorised) { await _revoked(); return; }
      if (e.status == 409) {
        msg = 'The server\'s clock is already right.';
        if (mounted) setState(() => _skew = null);
      } else {
        msg = e.message;
      }
    } catch (_) {
      msg = 'Could not reach the server.';
    } finally {
      if (mounted) setState(() => _settingClock = false);
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    unawaited(_load());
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

  // Until the panel has answered, nothing can be changed (the safe default).
  bool get _canServices => caps?.serviceActions ?? false;
  VoidCallback? get _updatesApproval => (caps?.approvalNeededUpdates ?? false) && (caps?.approvalRequest ?? false) && (caps?.feature('approvals') ?? false) ? () => _openApprovals('updates_install') : null;
  bool get _canRunUpdates => caps?.updatesRun ?? false;
  bool get _canScheduleRestart => caps?.restartSchedule ?? false;

  /// Memory or disk in a few words for a gauge tile, such as "3.1 GB of 7.6 GB".
  String _usageWords(Usage? u) => u == null || u.total <= 0 ? '-' : '${formatBytes(u.used)}\nof ${formatBytes(u.total)}';

  Widget _topBar() => Row(children: [_serverChip(), const Spacer(), if (_canAlerts) _bell()]);

  Widget _backupsPage() => BackupsPage(
        topBar: _topBar(), client: client, serverName: widget.profile.name, canRun: caps?.backupRun ?? false, canRestore: (caps?.restore ?? false) && (caps?.feature('restore') ?? false), canCheck: (caps?.backupRun ?? false) && (caps?.feature('backup_check') ?? false), canDelete: (caps?.backupDelete ?? false) && (caps?.feature('backup_delete') ?? false), canOffsite: _canOffsite, guard: _guard, onRevoked: _revoked,
        onRequestApproval: (caps?.approvalNeededBackup ?? false) && (caps?.approvalRequest ?? false) && (caps?.feature('approvals') ?? false) ? () => _openApprovals('backup_run') : null);

  void _openUpdates() => Navigator.push(context, MaterialPageRoute(builder: (_) => UpdatesPage(
      client: client, canRunUpdates: _canRunUpdates, canScheduleRestart: _canScheduleRestart, guard: _guard, onRequestApproval: _updatesApproval)));

  void _openHealth() {
    final d = s;
    if (d != null) Navigator.push(context, MaterialPageRoute(builder: (_) => HealthPage(summary: d, serverName: widget.profile.name)));
  }

  void _connectionSheet() => showAppSheet<void>(
        context: context, showDragHandle: true, isScrollControlled: true, useSafeArea: true,
        builder: (_) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Connection', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            Text('Address', style: TextStyle(color: context.c.muted, fontSize: 12.5)),
            SelectableText(_pairing.host),
            const SizedBox(height: 10),
            Text('Certificate fingerprint (SHA-256), pinned when you paired', style: TextStyle(color: context.c.muted, fontSize: 12.5)),
            SelectableText(_pairing.fingerprint, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
            const SizedBox(height: 10),
            Text('The app only talks to a panel that shows exactly this certificate.', style: TextStyle(color: context.c.muted, fontSize: 12.5)),
            if (caps?.feature('panel_port') ?? false) ...[                       // 0.76.2, panel 7.9.83
              const SizedBox(height: 14),
              PanelPortSection(client: client, guard: _guard, serverName: widget.profile.name, onRevoked: _revoked,
                  canClose: caps?.panelportClose ?? false),
            ],
          ]),
        ),
      );

  List<MoreSection> _moreSections() {
    final many = widget.manager.servers.length > 1;
    return [
      MoreSection('Server', [
        MoreItem(Icons.dns_rounded, 'Servers', '${widget.manager.servers.length} paired - manage, rename, re-pair', () => Navigator.push(context, MaterialPageRoute(builder: (_) => ManageServersPage(manager: widget.manager)))),
        MoreItem(Icons.shield_outlined, 'Connection', 'Pinned certificate - ${_pairing.host}', _connectionSheet, color: context.c.ok, badge: 'secure'),
        if (many) MoreItem(Icons.grid_view_rounded, 'Fleet overview', 'All servers at a glance', () => Navigator.push(context, MaterialPageRoute(builder: (_) => FleetPage(manager: widget.manager, safety: widget.safety)))),
        if (s != null) MoreItem(Icons.favorite_rounded, 'Health score', 'Why it is ${healthScore(s!).score}', _openHealth, color: context.c.ok),
        MoreItem(Icons.system_update_alt_rounded, 'Updates', 'Install updates, schedule a restart', _openUpdates),
        if (_canPower) MoreItem(Icons.power_settings_new_rounded, 'Restart or shut down', (caps?.powerNow ?? false) ? 'Now, after typing the server\'s name' : 'Ask a second administrator', _openPower, color: context.c.bad),
        if (_canPackages) MoreItem(Icons.apps_rounded, 'Software', (caps?.packagesChange ?? false) ? 'Find, install and remove packages' : 'Find packages', _openPackages, color: context.c.brand),
        if (_canPresets) MoreItem(Icons.terminal_rounded, 'Command presets', 'Quick commands set up on the server', _openPresets, color: context.c.brand),
        if (_canSnippets) MoreItem(Icons.content_copy_rounded, 'Snippets', 'Your Terminal snippets, to copy', _openSnippets, color: context.c.brand),
        MoreItem(Icons.widgets_rounded, 'Home-screen widget', 'Status on your home screen', () => Navigator.push(context, MaterialPageRoute(builder: (_) => WidgetPage(manager: widget.manager)))),
        if (_canFiles) MoreItem(Icons.folder_rounded, 'Files', 'Look, edit text files, versions, recycle bin', _openFiles, color: context.c.brand), // 0.76.26
        if (_canContainers) MoreItem(Icons.view_in_ar_rounded, 'Containers', 'Docker: what runs, its log, start and stop', _openContainers, color: context.c.brand),
        if (_canStacks) MoreItem(Icons.layers_rounded, 'Stacks', 'Compose stacks: deploy, update, take down', _openStacks, color: context.c.brand),
        if (_canTemplates) MoreItem(Icons.add_box_rounded, (caps?.feature('app_store') ?? false) ? 'App store' : 'App templates',
            (caps?.feature('app_store') ?? false) ? 'Templates, LinuxServer.io and Docker Hub' : 'Start an app, or make it a stack', _openTemplates, color: context.c.brand),
        if (_canDisks) MoreItem(Icons.storage_rounded, 'Disk health', 'SMART health, temperature and wear of each disk', _openDisks, color: context.c.ok),
        if (_canUptime) MoreItem(Icons.monitor_heart_outlined, 'Uptime', 'Websites, ports and services: up or down', _openUptime, color: context.c.ok),
        if (_canJournal) MoreItem(Icons.receipt_long_outlined, 'Logs', 'The system journal: errors over time, search, details', _openJournal),
        if (_canHangGuard) MoreItem(Icons.health_and_safety_rounded, 'Hang guard', 'How the last boot ended; keep it from freezing', _openHangGuard, color: context.c.ok),
        if (_canClock) MoreItem(Icons.schedule_rounded, 'Clock', 'Is the time right? Sign-in codes need it', _openClock, color: context.c.brand),
        if (_canFreeSpace) MoreItem(Icons.cleaning_services_rounded, 'Free up space', 'How full the disk is and what could go', _openFreeSpace, color: context.c.warn),
        if (_canVpn) MoreItem(Icons.vpn_lock_rounded, 'VPN', 'Devices and servers on the Quick VPN', _openVpn, color: context.c.ok),
        if (_canHistory) MoreItem(Icons.show_chart_rounded, 'Performance', 'CPU, memory, disk and load over time', _openPerformance, color: const Color(0xFF7C3AED)),
      ]),
      MoreSection('Safety', [
        MoreItem(Icons.lightbulb_outline_rounded, 'Tips and setup list', Tips.instance.on ? 'On' : 'Off', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TipsPage())), color: context.c.brand),
        MoreItem(Icons.fingerprint_rounded, 'Ask for fingerprint or PIN', 'Before updates, restarts, backups and reboots', () => Navigator.push(context, MaterialPageRoute(builder: (_) => SafetyPage(safety: widget.safety))), color: context.c.ok),
        if (_canMaintenance) MoreItem(Icons.construction_rounded, 'Maintenance mode', maint?.active != null ? 'In progress' : 'Plan work, hold alerts', _openMaintenance, color: context.c.warn),
        if (_canApprovals) MoreItem(Icons.how_to_reg_rounded, 'Approvals', (approvalsWaiting ?? 0) > 0 ? '$approvalsWaiting waiting' : 'Two people must agree', _openApprovals, color: (approvalsWaiting ?? 0) > 0 ? context.c.warn : context.c.brand),
        if (_canTemp) MoreItem(Icons.qr_code_2_rounded, 'Temporary access', 'Read-only QR for another phone', _openTemp, color: context.c.brand),
        if (caps?.feature('signin_known') ?? false) MoreItem(Icons.devices_rounded, 'Where I signed in from', 'Known addresses and browsers; forget one', // 0.76.6, panel 7.9.89
            () => Navigator.push(context, MaterialPageRoute(builder: (_) => SigninKnownPage(client: client, serverName: widget.profile.name, onRevoked: _revoked)))),
      ]),
      MoreSection('Alerts and records', [
        if (_canPush) MoreItem(Icons.notifications_active_outlined, 'Push alerts', 'Instant alerts through the ntfy app', _openPush, color: context.c.warn),
        if (_canRecords) MoreItem(Icons.fact_check_outlined, 'Activity', 'Audit log and incident timeline', _openRecords),
        if ((caps?.feature('weekly_report') ?? false) && (caps?.view ?? false)) MoreItem(Icons.summarize_outlined, 'Weekly report', 'Disk, memory, alerts and backups, once a week', // 0.76.15
            () => Navigator.push(context, MaterialPageRoute(builder: (_) => WeeklyReportPage(client: client, canManage: caps?.weeklyReportManage ?? false, onRevoked: _revoked))),
            color: context.c.brand),
      ]),
    ];
  }

  Widget _serverChip() => InkWell(
        borderRadius: BorderRadius.circular(99),
        onTap: () => showServerPicker(context, widget.manager),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 7, 8, 7),
          decoration: BoxDecoration(color: context.c.card, borderRadius: BorderRadius.circular(99), border: Border.all(color: context.c.border)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 9, height: 9, decoration: BoxDecoration(color: statusColor(context, widget.profile.status), shape: BoxShape.circle)),
            const SizedBox(width: 8),
            ConstrainedBox(constraints: const BoxConstraints(maxWidth: 190), child: Text(widget.profile.name, overflow: TextOverflow.ellipsis, style: TextStyle(color: context.c.ink, fontWeight: FontWeight.w700, fontSize: 14))),
            Icon(Icons.keyboard_arrow_down_rounded, color: context.c.muted, size: 20),
          ]),
        ),
      );

  Widget _bell() => IconButton(
        tooltip: 'Alerts',
        style: IconButton.styleFrom(backgroundColor: context.c.card, side: BorderSide(color: context.c.border)),
        icon: Badge(
          isLabelVisible: (counts?.unread ?? 0) > 0,
          label: Text('${counts?.unread ?? 0}'),
          backgroundColor: (counts?.unreadCritical ?? 0) > 0 ? context.c.bad : context.c.brand,
          child: Icon(Icons.notifications_none_rounded, color: context.c.ink),
        ),
        onPressed: () => setState(() => tab = 2),
      );

  Widget _banner(Summary d) {
    final h = healthScore(d);
    final IconData icon;
    final Color color;
    final String title;
    if (d.critical > 0) {
      icon = Icons.error_rounded; color = context.c.bad;
      title = d.critical == 1 ? '1 critical alert' : '${d.critical} critical alerts';
    } else if (d.warning > 0) {
      icon = Icons.warning_amber_rounded; color = context.c.warn;
      title = d.warning == 1 ? '1 warning' : '${d.warning} warnings';
    } else if (!d.alertsKnown) {
      icon = Icons.help_outline_rounded; color = context.c.muted; title = 'Alerts unavailable';
    } else if (h.score < 85) {
      icon = Icons.warning_amber_rounded; color = context.c.warn; title = 'Needs a look';
    } else {
      icon = Icons.shield_outlined; color = context.c.ok; title = 'All systems healthy';
    }
    final age = lastOk == null ? null : DateTime.now().difference(lastOk!).inSeconds;
    // 0.73.0: the big health ring of the new look in place of the coloured banner; the same words and colours
    final note = [if (age != null) 'Checked ${formatAge(age)}', if (d.rebootRequired) 'A restart is needed'].join(' - ');
    // the key changes with the kind of state (the icon the old banner showed), so screen readers hear the new state
    return HealthHero(key: ValueKey('hero-${icon.codePoint}'), score: h.score, title: title, color: color, note: note.isEmpty ? null : note, onWhy: _openHealth);
  }

  Widget _overview(Summary? d) {
    final c = context.c;
    // 0.74.6: the room for the floating bar is read below the Scaffold (this Builder's context). This State's own context
    // sits above it, where the bar does not count, so Home left only the phone's edge and its last row stayed under the bar.
    return Builder(builder: (inner) => SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + navRoom(inner)), children: [
          _topBar(),
          const SizedBox(height: 14),
          // 0.73.0: the server's logo tile beside its name, as in the new look
          Padding(padding: const EdgeInsets.fromLTRB(2, 0, 4, 6), child: Row(children: [
            LogoTile(distro),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(d?.hostname.isNotEmpty == true ? d!.hostname : widget.profile.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: c.ink, fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.4)),
              if (d != null) Text('${d.os.isEmpty ? '' : '${d.os} - '}up ${formatUptime(d.uptime)}', maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.muted, fontSize: 13)),
            ])),
          ])),
          Padding(padding: const EdgeInsets.fromLTRB(4, 0, 0, 10), child: Row(children: [
            Container(width: 8, height: 8, decoration: BoxDecoration(color: error != null ? c.bad : paused ? c.muted : c.ok, shape: BoxShape.circle)),
            const SizedBox(width: 8),
            Expanded(child: Text(error != null ? 'Offline - trying again every 5 s' : paused ? 'Paused' : 'Live - refreshing every 5 s', style: TextStyle(color: c.muted, fontSize: 12.5))),
            TextButton(onPressed: () => setState(() => paused = !paused), style: TextButton.styleFrom(minimumSize: const Size(0, 30), padding: const EdgeInsets.symmetric(horizontal: 10)), child: Text(paused ? 'Resume' : 'Pause')),
          ])),
          const ScreenTip('home'),                                           // 0.72.0
          if (caps?.feature('setup') ?? false) SetupCard(client: client, onOpen: _openSetupScreen),   // panel 7.9.66
          if (_certUnproved)                                                                         // 0.75.6, panel 7.9.79
            Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(
              'This server now shows a different certificate, and it could not prove it is the same panel. That happens after a new '
              'certificate on a panel older than 7.9.79, or when someone is in between. Check the fingerprint on the server '
              '(sudo openssl x509 -in /etc/ssl/certs/adminpanel.crt -noout -fingerprint -sha256), then use Re-pair: More, Servers, the menu beside this server.')),
          if (_moveFailedPort != null)                                                               // 0.75.4, panel 7.9.76
            Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(
              'This server moved to port $_moveFailedPort, but this phone could not reach it there, so it still uses the old port'
              '${_moveFailedUntil == null ? '' : ', which works until ${formatWhen(DateTime.fromMillisecondsSinceEpoch(_moveFailedUntil! * 1000))}'}. '
              'If a router or a cloud firewall lets only the old port through, open port $_moveFailedPort there too. '
              'Or type the address this phone should use: More, Servers, the menu beside this server, Edit.',
              color: c.warn)),
          if (clockFarOff(_skew) && !_skewHidden && error == null)                                   // 0.75.2, panel 7.9.74
            ClockSkewCard(
              skew: _skew!, busy: _settingClock,
              onFix: _canSetClock ? _setClock : null,
              onOpen: _canClock ? _openClock : null,
              onHide: () => setState(() => _skewHidden = true),
            ),
          if (error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(error!)),
          if (d == null && error == null) const Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator())),
          if (d != null) ..._overviewBody(d),
        ]),
      ),
    ));
  }

  /// The Overview cards below the status line, laid out by HomeTop for the room there is (0.75.9: on a tablet the health
  /// ring beside the dials and tiles).
  List<Widget> _overviewBody(Summary d) {
    final c = context.c;
    // 0.75.9: the two tiles of a row are the same height (a tile may take two lines now)
    Widget pair(Widget a, Widget b) => Padding(padding: const EdgeInsets.only(bottom: 10),
        child: IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Expanded(child: a), const SizedBox(width: 10), Expanded(child: b)])));
    // 0.73.0: three small gauges side by side (CPU purple, memory teal, disk ember), each opening the graphs when it can;
    // 0.74.4: in the dial style of the preview, each with its part's symbol
    final VoidCallback? graphs = _canHistory ? _openPerformance : null;
    final dials = IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [   // 0.73.2: the three tiles the same height
      Expanded(child: GaugeTile(percent: d.cpu, label: 'CPU', caption: Dial.busyWord(d.cpu), part: GaugePart.cpu, onTap: graphs)),
      const SizedBox(width: 10),
      Expanded(child: GaugeTile(percent: d.mem?.percent, label: 'Memory', caption: _usageWords(d.mem), part: GaugePart.mem, onTap: graphs)),
      const SizedBox(width: 10),
      Expanded(child: GaugeTile(percent: d.disk?.percent, label: 'Disk', caption: _usageWords(d.disk), part: GaugePart.disk,
          note: d.diskFullWords, onTap: d.diskFullWords != null && _canFreeSpace ? _openFreeSpace : graphs)), // 0.76.12: full soon: what could give space back
    ]));
    final Widget? maintCard = maint?.active == null ? null :
          InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: _openMaintenance,
            child: Panel(child: Row(children: [
              IconBadge(Icons.construction_rounded, c.warn, size: 40),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Maintenance in progress', style: TextStyle(color: c.ink, fontWeight: FontWeight.w800)),
                Text(maint!.muting ? 'New alerts are being held. Tap for details.' : 'Tap for details.', style: TextStyle(color: c.muted, fontSize: 13)),
              ])),
              Icon(Icons.chevron_right_rounded, color: c.muted),
            ])),
          );
    final tiles = <Widget>[
      pair(
        StatTile(icon: Icons.dns_rounded, color: c.brand, value: 'Services', caption: _canServices ? 'Logs, start, stop' : 'Status and logs', onTap: () => setState(() => tab = 1)),
        StatTile(icon: Icons.system_update_alt_rounded, color: d.rebootRequired ? c.warn : c.ok, value: d.rebootRequired ? 'Restart needed' : 'Updates', caption: 'Install, schedule restart', onTap: _openUpdates),
      ),
      pair(
        StatTile(
          icon: Icons.backup_rounded, color: (d.backupLine ?? '').contains('FAILED') ? c.bad : c.ok,
          value: d.backupLine ?? 'Backups', caption: 'Status and history', onTap: _canBackups ? () => setState(() => tab = 3) : null,
        ),
        StatTile(
          icon: Icons.notifications_none_rounded, color: d.critical > 0 ? c.bad : d.warning > 0 ? c.warn : c.brand,
          value: d.critical + d.warning == 0 ? 'No alerts' : '${d.critical + d.warning} ${d.critical + d.warning == 1 ? 'alert' : 'alerts'}',
          caption: 'Open the alert list', onTap: _canAlerts ? () => setState(() => tab = 2) : null,
        ),
      ),
    ];
    return [
      // 0.75.9: on a tablet in landscape the ring sits beside the dials and tiles (HomeTop picks the layout by its width)
      HomeTop(hero: _banner(d), dials: dials, side: [if (maintCard != null) ...[maintCard, const SizedBox(height: 12)], ...tiles]),
      const Padding(padding: EdgeInsets.fromLTRB(4, 8, 4, 8), child: Text('QUICK ACTIONS', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 0.6))),
      Wrap(spacing: 8, runSpacing: 8, children: [
        ActionChip(avatar: const Icon(Icons.refresh_rounded, size: 18), label: const Text('Refresh'), onPressed: _load),
        if (_canRecords) ActionChip(avatar: const Icon(Icons.timeline_rounded, size: 18), label: const Text('Timeline'), onPressed: _openRecords),
        if (_canHistory) ActionChip(avatar: const Icon(Icons.show_chart_rounded, size: 18), label: const Text('History'), onPressed: _openPerformance),
        ActionChip(avatar: const Icon(Icons.favorite_border_rounded, size: 18), label: const Text('Health'), onPressed: _openHealth),
      ]),
      if (d.alerts.isNotEmpty) ...[
        const SectionTitle('Needs attention'),
        Panel(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(children: [
            for (var i = 0; i < d.alerts.length; i++) ...[
              if (i > 0) const Divider(),
              ListTile(
                dense: true,
                onTap: () => _openAlertItem(d.alerts[i]),   // 0.74.3: tap to deal with it
                leading: Icon(Icons.circle, size: 12, color: d.alerts[i].severity == 'critical' ? c.bad : c.warn),
                title: Text(d.alerts[i].title, style: TextStyle(color: c.ink, fontWeight: FontWeight.w600)),
                subtitle: d.alerts[i].detail.isEmpty ? null : Text(d.alerts[i].detail, style: TextStyle(color: c.muted)),
                trailing: Icon(Icons.chevron_right_rounded, color: c.muted),
              ),
            ],
          ]),
        ),
      ],
    ];
  }

  Widget _noTab(String text) => SafeArea(child: Center(child: Padding(padding: const EdgeInsets.all(32), child: Text(text, textAlign: TextAlign.center, style: TextStyle(color: context.c.muted)))));

  Widget _tabBody() {
    switch (tab) {
      case 1:
        return ServicesPage(key: const ValueKey('tab-services'), client: client, canChange: _canServices, guard: _guard, dependents: _canDependents, memory: caps?.feature('service_memory') ?? false, topBar: _topBar());
      case 2:
        return _canAlerts
            ? NotificationsPage(
                key: const ValueKey('tab-alerts'), client: client, onForget: _revoked, onOpen: _openEvent, onCountsChanged: _loadCounts,
                onAlerts: (on) => widget.manager.setAlerts(widget.profile.id, on), topBar: _topBar())
            : _noTab('Alerts are not available on this panel. Update the panel to 6.5.0 or newer.');
      case 3:
        return _canBackups ? KeyedSubtree(key: const ValueKey('tab-backups'), child: _backupsPage()) : _noTab('Backups are not available on this panel. Update the panel to 6.7.0 or newer.');
      case 4:
        return MorePage(serverName: widget.profile.name, sections: _moreSections(), mode: widget.mode, onMode: widget.onMode, onUnpair: _signOut);
      default:
        return _overview(s);
    }
  }

  @override
  Widget build(BuildContext context) {
    final unread = counts?.unread ?? 0;
    return PopScope(
      canPop: tab == 0,
      onPopInvokedWithResult: (didPop, _) { if (!didPop) setState(() => tab = 0); },
      child: Scaffold(
        extendBody: true,   // 0.73.1: the page scrolls on under the frosted bar instead of stopping at a hard edge
        body: _tabBody(),
        bottomNavigationBar: FloatingNavBar(bar: NavigationBar(
          selectedIndex: tab,
          onDestinationSelected: (i) => setState(() => tab = i),
          destinations: [
            const NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home_rounded), label: 'Home'),
            const NavigationDestination(icon: Icon(Icons.dns_outlined), selectedIcon: Icon(Icons.dns_rounded), label: 'Services'),
            NavigationDestination(
              icon: Badge(isLabelVisible: unread > 0, label: Text('$unread'), backgroundColor: (counts?.unreadCritical ?? 0) > 0 ? context.c.bad : context.c.brand, child: const Icon(Icons.notifications_none_rounded)),
              selectedIcon: const Icon(Icons.notifications_rounded), label: 'Alerts'),
            const NavigationDestination(icon: Icon(Icons.cloud_upload_outlined), selectedIcon: Icon(Icons.cloud_upload_rounded), label: 'Backups'),
            const NavigationDestination(icon: Icon(Icons.menu_rounded), selectedIcon: Icon(Icons.menu_rounded), label: 'More'),
          ],
        )),
      ),
    );
  }
}
