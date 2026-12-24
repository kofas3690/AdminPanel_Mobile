import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'models.dart';
import 'notify.dart';
import 'ui.dart';
import 'vpn.dart' show isVpnEvent;
import 'clock.dart' show isClockEvent, isFleetClockEvent;
import 'uptime.dart' show isUptimeEvent;
import 'containers.dart' show isImageUpdateEvent;
import 'stacks.dart' show isContainerEvent;
import 'version.dart';

enum AlertFilter { all, critical, warning, info, unread }

/// The alert center: what went wrong on the server and when, newest first.
class NotificationsPage extends StatefulWidget {
  final PanelClient client;
  final Future<void> Function() onForget; // the panel said 401: this pairing is gone
  final void Function(AppEvent) onOpen; // deep link to the screen the alert is about
  final void Function() onCountsChanged;
  final Future<void> Function(bool) onAlerts; // remembers (per server) whether this phone checks for alerts while the app is closed
  final Widget? topBar; // set when shown as the Alerts tab: the server chip and bell row, with a large title instead of an app bar
  const NotificationsPage({super.key, required this.client, required this.onForget, required this.onOpen, required this.onCountsChanged, required this.onAlerts, this.topBar});
  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  static final Map<String, List<AppEvent>> _cache = {}; // last list per panel, shown (and labelled) when the panel cannot be reached
  AlertFilter filter = AlertFilter.all;
  List<AppEvent> items = const [];
  String? cursor, error;
  bool loading = true, loadingMore = false, stale = false;
  int unread = 0;

  @override
  void initState() { super.initState(); _load(); }

  ({String severity, bool unread}) get _q => switch (filter) {
        AlertFilter.critical => (severity: 'critical', unread: false),
        AlertFilter.warning => (severity: 'warning', unread: false),
        AlertFilter.info => (severity: 'info,ok', unread: false),
        AlertFilter.unread => (severity: '', unread: true),
        AlertFilter.all => (severity: '', unread: false),
      };

  Future<void> _load() async {
    try {
      final p = await widget.client.notifications(severity: _q.severity, unread: _q.unread);
      if (filter == AlertFilter.all) _cache[widget.client.host] = p.items.take(200).toList();
      if (mounted) setState(() { items = p.items; cursor = p.nextCursor; unread = p.counts.unread; error = null; stale = false; loading = false; });
      widget.onCountsChanged();
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onForget(); return; }
      final old = filter == AlertFilter.all ? _cache[widget.client.host] : null;
      if (mounted) setState(() { error = e.message; loading = false; if (old != null && items.isEmpty) { items = old; stale = true; } });
    }
  }

  Future<void> _more() async {
    final c = cursor;
    if (c == null || loadingMore) return;
    setState(() => loadingMore = true);
    try {
      final p = await widget.client.notifications(severity: _q.severity, unread: _q.unread, cursor: c);
      if (mounted) setState(() { items = [...items, ...p.items]; cursor = p.nextCursor; loadingMore = false; });
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onForget(); return; }
      if (mounted) setState(() { error = e.message; loadingMore = false; });
    }
  }

  Future<void> _open(AppEvent e) async {
    if (!e.read) {
      setState(() { items = [for (final x in items) x.id == e.id ? x.asRead() : x]; if (unread > 0) unread--; });
      try { await widget.client.markRead(ids: [e.id]); widget.onCountsChanged(); } on ApiError catch (_) {}
    }
    widget.onOpen(e);
  }

  Future<void> _markAll() async {
    try {
      await widget.client.markRead(all: true);
      await _load();
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onForget(); return; }
      if (mounted) setState(() => error = e.message);
    }
  }

  String _label(AlertFilter f) => switch (f) {
        AlertFilter.all => 'All', AlertFilter.critical => 'Critical', AlertFilter.warning => 'Warning', AlertFilter.info => 'Info', AlertFilter.unread => 'Unread',
      };

  Color _color(String sev) => switch (sev) { 'critical' => context.c.bad, 'warning' => context.c.warn, 'ok' => context.c.ok, _ => context.c.brand };
  IconData _icon(AppEvent e) => switch (e.type) {
        'service_failed' => Icons.cancel_rounded, 'service_recovered' => Icons.check_circle_rounded,
        final t when isServiceMemoryEvent(t) => Icons.memory_rounded, // panel 7.9.87: one service holds much of the memory, or keeps growing
        'backup_failed' || 'backup_overdue' || 'backup_succeeded' || 'backup_grew' || 'backup_missing' || 'backup_damaged' => Icons.backup_rounded,
        'disk_high' || 'disk_health' => Icons.storage_rounded, 'memory_high' || 'cpu_high' => Icons.memory_rounded,
        'security_updates' || 'updates_installed' => Icons.system_update_alt_rounded, 'reboot_required' => Icons.restart_alt_rounded,
        'certificate_expiring' => Icons.verified_user_rounded,
        'server_stopped' => Icons.health_and_safety_rounded, // panel 7.9.57: the last boot ended without shutting down
        'apt_held' => Icons.lock_outline_rounded, 'apt_free' => Icons.lock_open_rounded, // panel 6.58.0
        'signin_new' => Icons.login_rounded, // panel 7.9.77: a new sign-in, with Not me
        'signin_password_known' => Icons.password_rounded, // panel 7.9.101: the right password with a wrong code
        final t when isClockEvent(t) || isFleetClockEvent(t) => Icons.update_disabled_rounded, // panel 6.65.0 and 6.67.0
        'maintenance_started' || 'maintenance_ended' => Icons.construction_rounded,
        final t when isVpnEvent(t) => Icons.vpn_lock_rounded,
        final t when isImageUpdateEvent(t) => Icons.upgrade_rounded, // panel 6.80.0: a container's image has a newer version
        final t when isUptimeEvent(t) => Icons.monitor_heart_rounded, // panel 7.9.42: a monitor is down, or its certificate expires soon
        final t when isContainerEvent(t) => Icons.view_in_ar_rounded, // panel 6.84.0 and 6.88.0: a container in trouble, an automatic update
        _ => Icons.notifications_rounded,
      };

  Widget _item(AppEvent e) => InkWell(
        onTap: () => _open(e),
        child: Padding(
          padding: EdgeInsets.all(12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            IconBadge(_icon(e), e.muted ? context.c.muted : _color(e.severity), size: 38),
            SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(e.title, style: TextStyle(color: context.c.ink, fontSize: 14.5, fontWeight: e.read ? FontWeight.w500 : FontWeight.w800)),
              if (e.detail.isNotEmpty) Padding(padding: EdgeInsets.only(top: 2), child: Text(e.detail, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: context.c.muted, fontSize: 12.5))),
            ])),
            SizedBox(width: 8),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(_when(e), style: TextStyle(color: context.c.muted, fontSize: 11.5)),
              SizedBox(height: 6),
              if (e.muted) Pill('Held', context.c.muted),
              if (!e.read) Container(width: 9, height: 9, decoration: BoxDecoration(color: context.c.brand, shape: BoxShape.circle)),
            ]),
          ]),
        ),
      );

  String _when(AppEvent e) {
    final age = DateTime.now().millisecondsSinceEpoch ~/ 1000 - e.created;
    return e.created == 0 ? '' : age < 172800 ? formatAge(age < 0 ? 0 : age) : formatWhen(DateTime.fromMillisecondsSinceEpoch(e.created * 1000));
  }

  @override
  Widget build(BuildContext context) {
    final markAll = IconButton(tooltip: 'Mark all as read', icon: const Icon(Icons.done_all_rounded), onPressed: unread == 0 ? null : _markAll);
    final settings = IconButton(
      tooltip: 'Notification settings', icon: const Icon(Icons.tune_rounded),
      onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => NotifySettingsPage(client: widget.client, onAlerts: widget.onAlerts))),
    );
    final embedded = widget.topBar != null;
    return Scaffold(
      appBar: embedded ? null : AppBar(title: Text('Alerts'), actions: [markAll, settings]),
      body: Column(children: [
        if (embedded) TabHeader(topBar: widget.topBar!, title: 'Alerts', subtitle: unread > 0 ? '$unread unread' : 'Nothing unread', actions: [markAll, settings]),
        SizedBox(
          height: 52,
          child: ListView(scrollDirection: Axis.horizontal, padding: EdgeInsets.fromLTRB(16, 8, 16, 4), children: [
            for (final f in AlertFilter.values)
              Padding(
                padding: EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(f == AlertFilter.unread && unread > 0 ? 'Unread ($unread)' : _label(f)),
                  selected: filter == f,
                  onSelected: (_) { setState(() { filter = f; loading = true; items = const []; cursor = null; }); _load(); },
                ),
              ),
          ]),
        ),
        if (error != null) Padding(padding: EdgeInsets.fromLTRB(16, 4, 16, 4), child: Notice(stale ? '$error  Showing the last list this phone saw.' : error!)),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: loading
                ? ListView(children: [Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator()))])
                : items.isEmpty
                    ? ListView(children: [
                        Padding(
                          padding: EdgeInsets.fromLTRB(32, 80, 32, 0),
                          child: Column(children: [
                            IconBadge(Icons.notifications_none_rounded, context.c.ok, size: 72),
                            SizedBox(height: 16),
                            Text(filter == AlertFilter.all ? 'No alerts' : 'Nothing here', style: TextStyle(color: context.c.ink, fontSize: 19, fontWeight: FontWeight.w700)),
                            SizedBox(height: 6),
                            Text('New problems on your server will appear here.', textAlign: TextAlign.center, style: TextStyle(color: context.c.muted)),
                          ]),
                        ),
                      ])
                    : ListView(padding: EdgeInsets.fromLTRB(16, 4, 16, 24 + navRoom(context)), children: [
                        // 0.74.0, the new look: under TODAY and EARLIER, each group in one glass card
                        for (final g in alertGroups(items, DateTime.now())) ...[
                          Padding(
                            padding: EdgeInsets.fromLTRB(4, 8, 4, 8),
                            child: Text(g.$1, style: TextStyle(color: context.c.muted, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.8)),
                          ),
                          Card(
                            clipBehavior: Clip.antiAlias,
                            child: Column(children: [
                              for (var i = 0; i < g.$2.length; i++) ...[
                                if (i > 0) Divider(height: 1),
                                _item(g.$2[i]),
                              ],
                            ]),
                          ),
                          SizedBox(height: 6),
                        ],
                        if (cursor != null)
                          Padding(
                            padding: EdgeInsets.only(top: 4),
                            child: Center(child: loadingMore ? CircularProgressIndicator() : TextButton(onPressed: _more, child: Text('Load older alerts'))),
                          ),
                      ]),
          ),
        ),
      ]),
    );
  }
}

/// The alert list in groups for the new look (0.74.0): ('TODAY', the alerts since midnight on this phone), then
/// ('EARLIER', the rest), in the order the panel sent them; a group with nothing in it is left out. An alert with no
/// time (0) counts as earlier.
List<(String, List<AppEvent>)> alertGroups(List<AppEvent> items, DateTime now) {
  final midnight = DateTime(now.year, now.month, now.day).millisecondsSinceEpoch ~/ 1000;
  final today = [for (final e in items) if (e.created >= midnight) e];
  final earlier = [for (final e in items) if (e.created < midnight) e];
  return [if (today.isNotEmpty) ('TODAY', today), if (earlier.isNotEmpty) ('EARLIER', earlier)];
}

/// Whether the phone checks for alerts while the app is closed, and how serious they must be.
class NotifySettingsPage extends StatefulWidget {
  final PanelClient client;
  final Future<void> Function(bool) onAlerts;
  const NotifySettingsPage({super.key, required this.client, required this.onAlerts});
  @override
  State<NotifySettingsPage> createState() => _NotifySettingsPageState();
}

class _NotifySettingsPageState extends State<NotifySettingsPage> {
  DeviceReg? dev;
  String? error;
  bool busy = false;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final d = await widget.client.myDevice();
      if (mounted) setState(() { dev = d; error = null; });
    } on ApiError catch (e) {
      if (mounted) setState(() => error = e.message);
    }
  }

  Future<void> _toggle(bool on) async {
    setState(() { busy = true; error = null; });
    try {
      if (on) {
        final allowed = await askPermission();
        final d = await widget.client.registerDevice(appVersion);
        await widget.onAlerts(true); // the app then starts the background check for the servers that want it
        // instant alerts: the ntfy app hands over this server's address a moment later, and the app passes it to the panel
        Future.delayed(const Duration(seconds: 4), () { if (mounted) _load(); });
        if (mounted) setState(() { dev = d; if (!allowed) error = isIOS ? 'iOS is blocking notifications for this app. Allow them in Settings, Notifications, AdminPanel. On an iPhone alerts only arrive while the app is open.' : 'Android is blocking notifications for this app. Allow them in the phone settings (Apps, AdminPanel, Notifications).'; });
      } else {
        final d = await widget.client.unregisterDevice();
        await widget.onAlerts(false);
        if (mounted) setState(() => dev = d);
      }
    } on ApiError catch (e) {
      if (mounted) setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _severity(String v) async {
    try {
      final d = await widget.client.setPrefs(v);
      if (mounted) setState(() { dev = d; error = null; });
    } on ApiError catch (e) {
      if (mounted) setState(() => error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = dev;
    final on = d?.registered ?? false;
    return Scaffold(
      appBar: AppBar(title: Text('Notification settings')),
      body: ListView(padding: EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
        if (error != null) Padding(padding: EdgeInsets.only(bottom: 12), child: Notice(error!)),
        Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('Alerts while the app is closed', style: TextStyle(color: context.c.ink, fontWeight: FontWeight.w700)),
              subtitle: Text(deliveryLine(d, android: backgroundSupported), style: TextStyle(color: context.c.muted)),
              value: on,
              onChanged: d == null || busy ? null : _toggle,
            ),
            if (on) ...[
              Divider(),
              Text('Tell me about', style: TextStyle(color: context.c.muted, fontSize: 12.5, fontWeight: FontWeight.w700)),
              SizedBox(height: 8),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'info', label: Text('Everything')),
                  ButtonSegment(value: 'warning', label: Text('Warnings+')),
                  ButtonSegment(value: 'critical', label: Text('Critical')),
                ],
                selected: {d?.minSeverity ?? 'info'},
                onSelectionChanged: (s) => _severity(s.first),
              ),
            ],
          ]),
        ),
        SizedBox(height: 12),
        Notice(d?.instant ?? false
            ? 'The panel sends a tiny wake-up through the ntfy app (no alert text), and AdminPanel then fetches the alert itself. The phone must be able to reach the panel at that moment (Wi-Fi or the VPN). The check about every 15 minutes keeps running as a backup. Notifications show only a title; details stay in the app. If you unpair this phone, alerts stop.'
            : 'Android decides the exact time of each check to save battery, so an alert can arrive up to about 15 to 30 minutes late. With the free ntfy app installed and panel 6.48.0 or newer they arrive at once. Notifications show only a title; details stay in the app. If you unpair this phone, checks stop.',
            color: context.c.muted),
      ]),
    );
  }
}
