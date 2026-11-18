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
  const DashboardPage({super.key, required this.pairing, required this.client, required this.onForget});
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
    timer = Timer.periodic(const Duration(seconds: 15), (_) => _load());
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

  bool _canChange(Summary d) => d.role == 'admin' || d.role == 'operator';

  Widget _status(Summary d) {
    final IconData icon;
    final Color color;
    final String title;
    String? sub;
    if (d.critical > 0) {
      icon = Icons.error_rounded; color = Palette.bad;
      title = d.critical == 1 ? '1 critical alert' : '${d.critical} critical alerts';
      if (d.warning > 0) sub = '${d.warning} more warnings';
    } else if (d.warning > 0) {
      icon = Icons.warning_amber_rounded; color = Palette.warn;
      title = d.warning == 1 ? '1 warning' : '${d.warning} warnings';
    } else if (!d.alertsKnown) {
      icon = Icons.help_outline_rounded; color = Palette.muted; title = 'Alerts unavailable';
    } else {
      icon = Icons.check_circle_rounded; color = Palette.ok; title = 'All systems normal';
    }
    if (d.rebootRequired) sub = sub == null ? 'A restart is needed' : '$sub - a restart is needed';
    return Panel(
      child: Row(children: [
        IconBadge(icon, color, size: 48),
        const SizedBox(width: 14),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(color: Palette.ink, fontSize: 17, fontWeight: FontWeight.w700)),
          if (sub != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(sub, style: const TextStyle(color: Palette.muted, fontSize: 13))),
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
        title: const Text('AdminPanel'),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert),
            onSelected: (_) => _signOut(),
            itemBuilder: (_) => const [PopupMenuItem(value: 'out', child: Text('Unpair this phone'))],
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 28), children: [
          if (error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(error!)),
          if (d == null && error == null) const Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator())),
          if (d != null) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 14),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(d.hostname, style: const TextStyle(color: Palette.ink, fontSize: 26, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Text('${d.os}${d.os.isEmpty ? '' : '  -  '}up ${formatUptime(d.uptime)}', style: const TextStyle(color: Palette.muted, fontSize: 13.5)),
                ])),
                const SizedBox(width: 8),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Pill(d.readOnly ? 'Look only' : d.role.isEmpty ? 'phone' : d.role, d.readOnly ? Palette.muted : Palette.brand),
                  const SizedBox(height: 4),
                  Text(widget.pairing.user, style: const TextStyle(color: Palette.muted, fontSize: 12)),
                ]),
              ]),
            ),
            _status(d),
            const SizedBox(height: 12),
            Panel(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 18),
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Ring(percent: d.cpu, label: 'CPU'),
                Ring(percent: d.mem?.percent, label: 'Memory', caption: _caption(d.mem)),
                Ring(percent: d.disk?.percent, label: 'Disk', caption: _caption(d.disk)),
              ]),
            ),
            const SectionTitle('Manage'),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: ActionTile(
                icon: Icons.dns_rounded, color: Palette.brand, title: 'Services',
                subtitle: _canChange(d) ? 'Logs, start, stop, restart' : 'Status and logs',
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ServicesPage(client: widget.client, canChange: _canChange(d)))),
              )),
              const SizedBox(width: 12),
              Expanded(child: ActionTile(
                icon: Icons.system_update_alt_rounded, color: d.rebootRequired ? Palette.warn : Palette.ok, title: 'Updates',
                subtitle: d.rebootRequired ? 'A restart is needed' : 'Install updates, schedule a restart',
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => UpdatesPage(client: widget.client, canChange: _canChange(d)))),
              )),
            ]),
            if (d.backupLine != null) ...[
              const SizedBox(height: 12),
              Panel(child: Row(children: [
                IconBadge(Icons.backup_rounded, d.backupLine!.contains('FAILED') ? Palette.bad : Palette.brand),
                const SizedBox(width: 14),
                Expanded(child: Text(d.backupLine!, style: const TextStyle(color: Palette.ink, fontSize: 15, fontWeight: FontWeight.w600))),
              ])),
            ],
            if (d.alerts.isNotEmpty) ...[
              const SectionTitle('Needs attention'),
              Panel(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(children: [
                  for (var i = 0; i < d.alerts.length; i++) ...[
                    if (i > 0) const Divider(),
                    ListTile(
                      dense: true,
                      leading: Icon(Icons.circle, size: 12, color: d.alerts[i].severity == 'critical' ? Palette.bad : Palette.warn),
                      title: Text(d.alerts[i].title, style: const TextStyle(color: Palette.ink, fontWeight: FontWeight.w600)),
                      subtitle: d.alerts[i].detail.isEmpty ? null : Text(d.alerts[i].detail, style: const TextStyle(color: Palette.muted)),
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
