import 'dart:async';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'models.dart' show formatBytes;
import 'ui.dart';
import 'vpn.dart';

/// The server's Quick VPN: on or off, which devices and servers are connected, and what is wrong. Read only: changes are made on the
/// web panel, because each one asks for the password and 2FA code again and hands out keys. Refreshes every 15 seconds while open.
class VpnPage extends StatefulWidget {
  final PanelClient client;
  final String serverName;
  final Future<void> Function() onRevoked;
  const VpnPage({super.key, required this.client, required this.serverName, required this.onRevoked});
  @override
  State<VpnPage> createState() => _VpnPageState();
}

class _VpnPageState extends State<VpnPage> {
  VpnStatus? data;
  String? error, note;
  bool loading = true, _inflight = false;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _load();
    _poll = Timer.periodic(const Duration(seconds: 15), (_) => _load(quiet: true));
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _load({bool quiet = false}) async {
    if (_inflight) return;
    _inflight = true;
    if (mounted && !quiet) setState(() => loading = true);
    try {
      final d = await widget.client.vpn();
      if (!mounted) return;
      setState(() { data = d; error = null; loading = false; });
    } on ApiError catch (e) {
      if (e.unauthorised) { _poll?.cancel(); await widget.onRevoked(); return; }
      if (!mounted) return;
      setState(() {
        error = e.oldPanel ? 'This panel does not have the VPN view. Update the panel to 6.39.0 or newer.' : e.message;
        loading = false;
      });
    } catch (_) {
      if (mounted) setState(() { error = 'Something unexpected went wrong while loading the VPN status.'; loading = false; });
    } finally {
      _inflight = false;
    }
  }

  Future<void> _copy(String text) async {
    try {
      await Clipboard.setData(ClipboardData(text: text));
      if (mounted) setState(() => note = 'Copied $text');
    } catch (_) {
      if (mounted) setState(() => note = 'Could not copy.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = data;
    return Scaffold(
      appBar: plainBar(),
      body: RefreshIndicator(
        onRefresh: () => _load(),
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 28), children: [
          PageHeading('VPN', subtitle: widget.serverName),
          if (error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(error!)),
          if (note != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(note!, color: context.c.ok)),
          if (loading && d == null) const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())),
          if (d != null) VpnView(data: d, onCopy: _copy, tool: widget.client.packageTool),
        ]),
      ),
    );
  }
}

/// The cards themselves, apart from loading, so they can be tested without a server.
class VpnView extends StatelessWidget {
  final VpnStatus data;
  final void Function(String text)? onCopy;
  final String tool; // the server's package tool, for the install command (panel 7.3.1)
  const VpnView({super.key, required this.data, this.onCopy, this.tool = 'apt'});

  String get _title => switch (data.state) {
        'hub' => data.up ? 'The VPN is on' : 'The VPN is set up but not running',
        'member' => (data.hub?.online ?? false) ? 'Joined a VPN' : 'Joined a VPN, not connected',
        'off' => 'The VPN is off',
        _ => 'WireGuard is not installed',
      };

  String get _detail {
    final d = data;
    switch (d.state) {
      case 'hub':
        return 'Private network ${d.subnet ?? '?'}. This server is ${d.address ?? '?'} inside it'
            '${d.port == null ? '' : ', listening on UDP port ${d.port}'}.';
      case 'member':
        final h = d.hub;
        return 'This server is ${d.address ?? '?'} in the private network ${d.subnet ?? '?'}'
            '${h == null || h.endpoint.isEmpty ? '' : ', run by the server at ${h.endpoint}'}. Link: ${h?.status ?? 'unknown'}.';
      case 'off':
        return 'Turn it on in the web panel (${d.where}). It asks for your password and 2FA code, then you add devices by QR code.';
      default:
        return 'Install WireGuard on the server first (sudo $tool install -y wireguard-tools), then turn the VPN on in the web panel (${d.where}).';
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final d = data;
    final good = d.isOn && d.up && d.problems.isEmpty && (d.state != 'member' || (d.hub?.online ?? false));
    final tone = !d.isOn ? c.muted : good ? c.ok : c.warn;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          IconBadge(d.isOn ? Icons.vpn_lock_rounded : Icons.lock_open_rounded, tone, size: 40),
          const SizedBox(width: 12),
          Expanded(child: Text(_title, style: TextStyle(color: c.ink, fontSize: 17, fontWeight: FontWeight.w800))),
        ]),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 6, children: [
          Pill(d.summary, tone),
          if (d.problems.isNotEmpty) Pill(d.problems.length == 1 ? '1 thing to fix' : '${d.problems.length} things to fix', c.warn),
          if (d.viaVpn) Pill('You are on the VPN', c.brand),
        ]),
        const SizedBox(height: 10),
        Text(_detail, style: TextStyle(color: c.muted, fontSize: 13.5)),
        if (d.kernel == false && !d.isOn) Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text("This server's kernel may not support WireGuard.", style: TextStyle(color: c.warn, fontSize: 13)),
        ),
        if (d.panelUrl != null) ...[
          const SizedBox(height: 10),
          Text('From a device on the VPN, this panel is at', style: TextStyle(color: c.ink, fontSize: 13.5)),
          _address(context, d.panelUrl!),
        ],
      ])),
      if (d.panelAccess != null) Padding(padding: const EdgeInsets.only(top: 12), child: _access(context, d.panelAccess!)),
      for (final p in d.problems) Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Notice(p.where.isEmpty ? p.text : '${p.text} On the web panel: ${p.where}.', color: c.warn),
      ),
      if (d.state == 'hub') ...[
        SectionTitle('Devices (${d.devices.length}${d.maxDevices > 0 ? ' of ${d.maxDevices}' : ''})'),
        if (d.devices.isEmpty)
          Panel(child: Text('No devices yet. Add a phone or laptop on the web panel: it shows a QR code for the WireGuard app.', style: TextStyle(color: c.muted, fontSize: 13.5)))
        else
          Panel(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6), child: Column(children: [for (final p in d.devices) _peer(context, p)])),
        SectionTitle('Servers (${d.servers.length})'),
        if (d.servers.isEmpty)
          Panel(child: Text('No other servers have joined. On the web panel, Add a server makes a join code for another server.', style: TextStyle(color: c.muted, fontSize: 13.5)))
        else
          Panel(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6), child: Column(children: [for (final p in d.servers) _peer(context, p)])),
      ],
      const SizedBox(height: 12),
      Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.desktop_windows_rounded, size: 18, color: c.muted),
          const SizedBox(width: 8),
          Expanded(child: Text('Changes are made on the web panel', style: TextStyle(color: c.ink, fontWeight: FontWeight.w800))),
        ]),
        const SizedBox(height: 6),
        Text('Turning the VPN on or off, adding or removing a device and making a join code are done in ${d.where}. '
            'Each asks for your password and 2FA code again.', style: TextStyle(color: c.muted, fontSize: 13)),
      ])),
    ]);
  }

  Widget _access(BuildContext context, VpnPanelAccess a) {
    final c = context.c;
    final tone = a.pending ? c.warn : a.vpnOnly == null ? c.muted : a.vpnOnly! ? c.ok : c.warn;
    return Panel(child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      IconBadge(a.vpnOnly == true && !a.pending ? Icons.lock_rounded : Icons.lock_open_rounded, tone, size: 40),
      const SizedBox(width: 12),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // a Wrap, not a Row: on a narrow screen or with large text the pill goes under the title instead of past the edge
        Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('Panel access', style: TextStyle(color: c.ink, fontWeight: FontWeight.w800, fontSize: 15.5)),
          Pill(a.title, tone),
        ]),
        const SizedBox(height: 6),
        Text(a.detail, style: TextStyle(color: c.muted, fontSize: 13)),
      ])),
    ]));
  }

  Widget _address(BuildContext context, String text) => Row(children: [
        Expanded(child: SelectableText(text, style: TextStyle(color: context.c.ink, fontFamily: 'monospace', fontSize: 13))),
        if (onCopy != null) IconButton(tooltip: 'Copy', icon: const Icon(Icons.copy_rounded, size: 18), onPressed: () => onCopy!(text)),
      ]);

  Widget _peer(BuildContext context, VpnPeer p) {
    final c = context.c;
    final traffic = p.rx + p.tx > 0 ? ' · ${formatBytes(p.rx)} in, ${formatBytes(p.tx)} out' : '';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Container(width: 10, height: 10, decoration: BoxDecoration(color: p.online ? c.ok : c.muted, shape: BoxShape.circle)),
        ),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Flexible(child: Text(p.name, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.ink, fontWeight: FontWeight.w700, fontSize: 15))),
            if (p.thisPhone) ...[const SizedBox(width: 8), Pill('This phone', c.brand)],
          ]),
          const SizedBox(height: 2),
          Text('${p.address.isEmpty ? '' : '${p.address} · '}${p.status}$traffic', style: TextStyle(color: c.muted, fontSize: 12.5)),
          if (p.panelUrl != null) _address(context, p.panelUrl!),
          if (p.panelMissing)   // panel 7.9.75
            Padding(padding: const EdgeInsets.only(top: 4), child: Text(
                p.panel == 'down'
                    ? 'Its panel does not answer at this address. If its port changed, set the new one in the web panel: Quick VPN, Servers, Panel port.'
                    : 'Something other than AdminPanel answers at this address. If its port changed, set the new one in the web panel: Quick VPN, Servers, Panel port.',
                style: TextStyle(color: c.warn, fontSize: 12.5, height: 1.3))),
        ])),
      ]),
    );
  }
}
