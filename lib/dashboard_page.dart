import 'dart:async';
import 'package:flutter/material.dart';
import 'api.dart';
import 'models.dart';
import 'services_page.dart';
import 'ui.dart';
import 'updates_page.dart';

class DashboardPage extends StatefulWidget {
  final Pairing pairing;
  final PanelClient client;
  final Future<void> Function() onForget;
  final ThemeMode mode;
  final Future<void> Function(ThemeMode) onMode;
  const DashboardPage({super.key, required this.pairing, required this.client, required this.onForget, required this.mode, required this.onMode});
  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  Summary? s;
  String? error;
  Timer? timer;

  @override
  void initState() {
    super.initState();
    _load();
    timer = Timer.periodic(Duration(seconds: 15), (_) => _load());
  }

  @override
  void dispose() { timer?.cancel(); widget.client.close(); super.dispose(); }

  Future<void> _load() async {
    try {
      final r = await widget.client.summary();
      if (mounted) setState(() { s = r; error = null; });
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onForget(); return; }   // revoked, expired or person removed
      if (mounted) setState(() => error = e.message);
    }
  }

  Future<void> _signOut() async {
    try { await widget.client.unpair(); } on ApiError catch (_) {}   // best effort; local data is wiped either way
    await widget.onForget();
  }

  Widget _themeRow(String label, ThemeMode m) => Row(children: [
        SizedBox(width: 28, child: widget.mode == m ? const Icon(Icons.check, size: 18) : null),
        Text('Theme: $label'),
      ]);

  bool _canChange(Summary d) => d.role == 'admin' || d.role == 'operator';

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
        title: Text('AdminPanel'),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert),
            onSelected: (v) {
              if (v == 'out') {
                _signOut();
              } else {
                widget.onMode(v == 'dark' ? ThemeMode.dark : v == 'light' ? ThemeMode.light : ThemeMode.system);
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 'system', child: _themeRow('Match phone', ThemeMode.system)),
              PopupMenuItem(value: 'light', child: _themeRow('Light', ThemeMode.light)),
              PopupMenuItem(value: 'dark', child: _themeRow('Dark', ThemeMode.dark)),
              const PopupMenuDivider(),
              const PopupMenuItem(value: 'out', child: Text('Unpair this phone')),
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
                  Text(widget.pairing.user, style: TextStyle(color: context.c.muted, fontSize: 12)),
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
            SectionTitle('Manage'),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: ActionTile(
                icon: Icons.dns_rounded, color: context.c.brand, title: 'Services',
                subtitle: _canChange(d) ? 'Logs, start, stop, restart' : 'Status and logs',
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ServicesPage(client: widget.client, canChange: _canChange(d)))),
              )),
              SizedBox(width: 12),
              Expanded(child: ActionTile(
                icon: Icons.system_update_alt_rounded, color: d.rebootRequired ? context.c.warn : context.c.ok, title: 'Updates',
                subtitle: d.rebootRequired ? 'A restart is needed' : 'Install updates, schedule a restart',
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => UpdatesPage(client: widget.client, canChange: _canChange(d)))),
              )),
            ]),
            if (d.backupLine != null) ...[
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
