import 'models.dart';

/// The server's Quick VPN (panel 6.39.0, contract section 25). Read only: the phone shows what is connected and what is wrong;
/// turning the VPN on and adding devices or servers stay on the web panel. Tolerant parsers: an odd field is "unknown", never invented.
int _i(Object? v) => v is num && v.isFinite && v >= 0 ? v.toInt() : 0;
int? _ago(Object? v) => v is num && v.isFinite && v >= 0 ? v.toInt() : null;
String _s(Object? v) => v is String ? v : '';
String? _ns(Object? v) => v is String && v.isNotEmpty ? v : null;

const vpnStates = {'hub', 'member', 'off', 'unavailable'};

/// VPN alerts from the panel (6.41.0): `vpn_down`, `vpn_server_lost`, `vpn_recovered` and so on. They open the VPN screen.
bool isVpnEvent(String type) => type.startsWith('vpn_');
const vpnMaxList = 250; // the panel never sends more; this only bounds a misbehaving server

/// How long ago, in words: "connected", "never connected" or "last seen 5 min ago".
String vpnLinkText(bool online, int? seenAgo) =>
    online ? 'connected' : seenAgo == null ? 'never connected' : 'last seen ${formatAge(seenAgo)}';

class VpnPeer {
  final String name, address;
  final bool online, thisPhone;
  final int? seenAgo; // seconds since the last handshake; null: never connected
  final int rx, tx;
  final String? panelUrl; // servers only: their panel at the VPN address
  /// Servers only (panel 7.9.75): what the hub last found at [panelUrl]: up, down, not_adminpanel, checking, or null.
  final String? panel;
  const VpnPeer({required this.name, this.address = '', this.online = false, this.thisPhone = false, this.seenAgo, this.rx = 0, this.tx = 0, this.panelUrl, this.panel});

  /// True when the hub found no AdminPanel at this server's link: its port probably changed.
  bool get panelMissing => panel == 'down' || panel == 'not_adminpanel';

  static VpnPeer? tryParse(Object? j, String fallback) {
    if (j is! Map) return null;
    final n = _s(j['name']).trim();
    return VpnPeer(
      name: n.isEmpty ? fallback : n,
      address: _s(j['address']),
      online: j['online'] == true,
      thisPhone: j['this_phone'] == true,
      seenAgo: _ago(j['seen_ago']),
      rx: _i(j['rx']),
      tx: _i(j['tx']),
      panelUrl: _ns(j['panel_url']),
      panel: const ['up', 'down', 'not_adminpanel', 'checking'].contains(j['panel']) ? j['panel'] as String : null,
    );
  }

  String get status => vpnLinkText(online, seenAgo);
}

class VpnProblem {
  final String id, text, where;
  const VpnProblem({required this.id, required this.text, this.where = ''});

  static VpnProblem? tryParse(Object? j) {
    if (j is! Map || _s(j['text']).isEmpty) return null;
    return VpnProblem(id: _s(j['id']), text: _s(j['text']), where: _s(j['where']));
  }
}

/// Who can reach this server's panel (panel 6.44.0). [vpnOnly] is null when the server could not read its firewall.
class VpnPanelAccess {
  final bool? vpnOnly;
  final bool pending; // a change is waiting to be kept on the web panel
  final int? port;
  const VpnPanelAccess({this.vpnOnly, this.pending = false, this.port});

  static VpnPanelAccess? tryParse(Object? j) {
    if (j is! Map) return null;
    final v = j['vpn_only'], p = j['port'];
    return VpnPanelAccess(vpnOnly: v is bool ? v : null, pending: j['pending'] == true, port: p is int && p > 0 && p < 65536 ? p : null);
  }

  String get title => pending ? 'A change is waiting' : vpnOnly == null ? 'Not known' : vpnOnly! ? 'Only through the VPN' : 'Open to everyone';
  String get detail {
    final pt = port == null ? 'its port' : 'port $port';
    if (pending) return 'A change to who can reach this panel is waiting to be kept on the web panel. If nobody keeps it, $pt reopens by itself within two minutes.';
    if (vpnOnly == null) return 'The server could not read its firewall, so who can reach the panel is not known.';
    if (vpnOnly!) return 'The panel\'s $pt is closed to everyone outside the VPN. Devices on the VPN reach it as usual.';
    return 'Anyone who can reach $pt sees the panel\'s sign-in page. To close it, open the panel through the VPN: VPN page, Panel access, Allow only the VPN.';
  }
}

/// For a server that joined another server's VPN: its link to the server that runs it.
class VpnHub {
  final String endpoint;
  final bool online;
  final int? seenAgo;
  const VpnHub({this.endpoint = '', this.online = false, this.seenAgo});
  String get status => vpnLinkText(online, seenAgo);
}

class VpnStatus {
  final String state; // hub, member, off or unavailable
  final bool? kernel; // false: the kernel may not support WireGuard; null: unknown
  final bool up, pending, viaVpn;
  final String? address, subnet, panelUrl;
  final int? port;
  final List<VpnPeer> devices, servers;
  final VpnHub? hub;
  final VpnPanelAccess? panelAccess; // null on panels before 6.44.0, and when the VPN is off
  final List<VpnProblem> problems;
  final int maxDevices, maxServers;
  final String where; // the web page that changes the VPN
  const VpnStatus({
    required this.state, this.kernel, this.up = false, this.pending = false, this.viaVpn = false, this.address, this.subnet, this.panelUrl, this.port,
    this.devices = const [], this.servers = const [], this.hub, this.panelAccess, this.problems = const [], this.maxDevices = 0, this.maxServers = 0, this.where = '',
  });

  static VpnStatus? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || !vpnStates.contains(d['state'])) return null;
    List<VpnPeer> peers(Object? v, String fallback) {
      if (v is! List) return const [];
      final out = <VpnPeer>[];
      for (final e in v) {
        final p = VpnPeer.tryParse(e, fallback);
        if (p != null) out.add(p);
        if (out.length >= vpnMaxList) break;
      }
      return out;
    }
    final probs = <VpnProblem>[];
    if (d['problems'] is List) {
      for (final e in d['problems'] as List) {
        final p = VpnProblem.tryParse(e);
        if (p != null) probs.add(p);
        if (probs.length >= 20) break;
      }
    }
    final h = d['hub'];
    final counts = d['counts'] is Map ? d['counts'] as Map : const {};
    final port = d['port'];
    final k = d['kernel'];
    return VpnStatus(
      state: d['state'] as String,
      kernel: k is bool ? k : null,
      up: d['up'] == true,
      pending: d['pending'] == true,
      viaVpn: d['via_vpn'] == true,
      address: _ns(d['address']),
      subnet: _ns(d['subnet']),
      panelUrl: _ns(d['panel_url']),
      port: port is int && port > 0 && port < 65536 ? port : null,
      devices: peers(d['devices'], 'device'),
      servers: peers(d['servers'], 'server'),
      hub: h is Map ? VpnHub(endpoint: _s(h['endpoint']), online: h['online'] == true, seenAgo: _ago(h['seen_ago'])) : null,
      panelAccess: VpnPanelAccess.tryParse(d['panel_access']),
      problems: probs,
      maxDevices: _i(counts['max_devices']),
      maxServers: _i(counts['max_servers']),
      where: _s(d['where']).isEmpty ? 'Networking, Configuration, VPN' : _s(d['where']),
    );
  }

  bool get isOn => state == 'hub' || state == 'member';
  int get devicesOnline => devices.where((p) => p.online).length;
  int get serversOnline => servers.where((p) => p.online).length;

  /// The one-line summary for the More list and the screen's heading pill.
  String get summary => switch (state) {
        'hub' => !up ? 'Set up, tunnel not running' : '$devicesOnline of ${devices.length} devices connected${servers.isEmpty ? '' : ', $serversOnline of ${servers.length} servers'}',
        'member' => (hub?.online ?? false) ? 'Joined, connected' : 'Joined, not connected',
        'off' => 'Off',
        _ => 'WireGuard not installed',
      };
}
