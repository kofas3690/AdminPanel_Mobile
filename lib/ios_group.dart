import 'dart:convert';
import 'dart:io';

/// Which App Group did the signing give this install? AltStore and Sideloadly re-sign the app and may rename the group
/// (or give none), so the name written at build time cannot be trusted. The answer is in the signature's provisioning
/// profile (embedded.mobileprovision) inside the app; the widget reads its own copy the same way (tools/ios_widget).

/// The App Groups listed in a provisioning profile. The file is a signed blob with a plain XML property list inside it.
List<String> groupsFromProfile(List<int> bytes) {
  final text = latin1.decode(bytes);
  final a = text.indexOf('<?xml');
  final b = text.indexOf('</plist>');
  if (a < 0 || b < a) return const [];
  final xml = text.substring(a, b + 8);
  final m = RegExp(r'<key>com\.apple\.security\.application-groups</key>\s*<array>(.*?)</array>', dotAll: true).firstMatch(xml);
  if (m == null) return const [];
  return [for (final s in RegExp(r'<string>([^<]+)</string>').allMatches(m.group(1)!)) s.group(1)!];
}

/// The group both sides use: the build-time name when it is there, else one that looks like ours, else the first one.
String pickGroup(List<String> groups, String fallback) {
  if (groups.contains(fallback)) return fallback;
  for (final g in groups) {
    if (g.toLowerCase().contains('adminpanel')) return g;
  }
  return groups.isEmpty ? fallback : groups.first;
}

/// The groups of this install, or none (not an iPhone, a simulator, or a signature without groups).
Future<List<String>> installedGroups() async {
  if (!Platform.isIOS) return const [];
  try {
    final f = File('${File(Platform.resolvedExecutable).parent.path}/embedded.mobileprovision');
    if (!await f.exists()) return const [];
    return groupsFromProfile(await f.readAsBytes());
  } catch (_) {
    return const [];
  }
}
