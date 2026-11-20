import 'dart:convert';
import 'dart:math';
import 'package:material_ui/material_ui.dart';
import 'models.dart';

/// Most servers one phone keeps. Bounded on purpose: every server is polled and cached.
const maxServers = 10;

const serverColors = <Color>[
  Color(0xFF2563EB), Color(0xFF16A34A), Color(0xFFD97706), Color(0xFF7C3AED), Color(0xFF0891B2), Color(0xFFDB2777),
];
const serverIcons = <IconData>[
  Icons.dns_rounded, Icons.cloud_rounded, Icons.storage_rounded, Icons.memory_rounded, Icons.home_rounded, Icons.school_rounded,
];

/// What the phone last learned about a server. "revoked" means the panel refused this phone's token (401).
const serverStatuses = {'ok', 'warning', 'critical', 'offline', 'revoked', 'unknown'};

/// One paired server: who it is (local ID, name, look) plus the pairing secrets. The fingerprint inside [pairing]
/// never changes except through an explicit re-pair.
class ServerProfile {
  final String id, name;
  final int color, icon; // indexes into serverColors / serverIcons
  final Pairing pairing;
  final String status;
  final int checkedAt; // seconds since 1970 of the last check, 0 = never
  final bool alerts; // this phone is registered for alerts while the app is closed

  const ServerProfile({
    required this.id, required this.name, required this.pairing,
    this.color = 0, this.icon = 0, this.status = 'unknown', this.checkedAt = 0, this.alerts = false,
  });

  /// A revoked server keeps its address and fingerprint (so re-pairing is one scan) but no token.
  bool get revoked => pairing.token.isEmpty;
  Color get tint => serverColors[color % serverColors.length];
  IconData get iconData => serverIcons[icon % serverIcons.length];

  ServerProfile copyWith({String? name, int? color, int? icon, Pairing? pairing, String? status, int? checkedAt, bool? alerts}) =>
      ServerProfile(
        id: id, name: name ?? this.name, pairing: pairing ?? this.pairing, color: color ?? this.color, icon: icon ?? this.icon,
        status: status ?? this.status, checkedAt: checkedAt ?? this.checkedAt, alerts: alerts ?? this.alerts,
      );

  Map<String, Object?> toJson() => {
        'schema': 1, 'id': id, 'name': name, 'color': color, 'icon': icon, 'status': status, 'checked_at': checkedAt, 'alerts': alerts,
        'host': pairing.host, 'fingerprint': pairing.fingerprint, 'token': pairing.token, 'user': pairing.user,
        'role': pairing.role, 'phone_id': pairing.phoneId, 'read_only': pairing.readOnly,
      };

  /// Tolerant: unknown keys are ignored, missing optional ones get defaults, a record without id, host or fingerprint is dropped.
  static ServerProfile? tryParse(Object? j) {
    if (j is! Map) return null;
    final id = j['id'], host = j['host'], fp = j['fingerprint'];
    if (id is! String || id.isEmpty || host is! String || host.isEmpty || fp is! String || fp.isEmpty) return null;
    String s(String k) => j[k] is String ? j[k] as String : '';
    int n(String k) { final v = j[k]; return v is num && v >= 0 ? v.toInt() : 0; }
    final status = serverStatuses.contains(j['status']) ? j['status'] as String : 'unknown';
    final name = s('name').trim();
    return ServerProfile(
      id: id, name: name.isEmpty ? host : name, color: n('color'), icon: n('icon'), status: status, checkedAt: n('checked_at'),
      alerts: j['alerts'] == true,
      pairing: Pairing(host, fp, s('token'), s('user'), s('role'), s('phone_id'), j['read_only'] == true),
    );
  }
}

String hostKey(String host) => host.trim().toLowerCase();
String sameFingerprint(String f) => PairPayload.normaliseFingerprint(f);

String newServerId() {
  final r = Random.secure();
  return 's${List.generate(8, (_) => r.nextInt(16).toRadixString(16)).join()}';
}

/// The first colour no server uses yet, so new servers are easy to tell apart.
int nextColor(List<ServerProfile> servers) {
  final used = {for (final s in servers) s.color % serverColors.length};
  for (var i = 0; i < serverColors.length; i++) {
    if (!used.contains(i)) return i;
  }
  return servers.length % serverColors.length;
}

/// The single pairing 0.2 to 0.7 kept in flat keys. Its profile gets a fixed ID so a migration that was interrupted
/// and runs again overwrites the same record instead of making a second one.
const legacyId = 'srv0';
const legacyKeys = ['host', 'fp', 'token', 'user', 'role', 'phone_id', 'ro', 'evt_seen'];

ServerProfile? legacyProfile(Map<String, String> m) {
  final host = m['host'], fp = m['fp'], token = m['token'];
  if (host == null || fp == null || token == null) return null;
  return ServerProfile(id: legacyId, name: host, pairing: Pairing(host, fp, token, m['user'] ?? '', m['role'] ?? '', m['phone_id'] ?? '', m['ro'] == '1'));
}

/// Every stored profile, in the saved order (records missing from the order list come last, by ID).
List<ServerProfile> readProfiles(Map<String, String> m) {
  final byId = <String, ServerProfile>{};
  for (final e in m.entries) {
    if (!e.key.startsWith('srv.')) continue;
    Object? j;
    try { j = jsonDecode(e.value); } catch (_) { continue; }
    final p = ServerProfile.tryParse(j);
    if (p != null) byId[p.id] = p;
  }
  var order = <String>[];
  try {
    final o = jsonDecode(m['srv_order'] ?? '[]');
    if (o is List) order = [for (final x in o) if (x is String) x];
  } catch (_) {}
  final out = <ServerProfile>[];
  for (final id in order) {
    final p = byId.remove(id);
    if (p != null) out.add(p);
  }
  final rest = byId.values.toList()..sort((a, b) => a.id.compareTo(b.id));
  return [...out, ...rest];
}

/// Dashboard and picker colour for what [Summary] says.
String statusFor(Summary d) => d.critical > 0 ? 'critical' : d.warning > 0 ? 'warning' : d.alertsKnown ? 'ok' : 'unknown';

String statusLabel(String s) => switch (s) {
      'ok' => 'Healthy', 'warning' => 'Warning', 'critical' => 'Critical', 'offline' => 'Offline', 'revoked' => 'Revoked', _ => 'Not checked',
    };
