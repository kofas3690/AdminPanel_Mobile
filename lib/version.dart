/// Keep equal to the version in pubspec.yaml (a test checks it).
const appVersion = '0.76.10';

/// True when [have] is at least [need]; both look like "0.6.0". Anything unreadable counts as "yes", so a typo on the
/// server can never lock the app out.
bool versionAtLeast(String have, String need) {
  List<int>? parse(String s) {
    final m = RegExp(r'^(\d+)\.(\d+)\.(\d+)').firstMatch(s.trim());
    return m == null ? null : [for (var i = 1; i <= 3; i++) int.parse(m.group(i)!)];
  }
  final a = parse(have), b = parse(need);
  if (a == null || b == null) return true;
  for (var i = 0; i < 3; i++) {
    if (a[i] != b[i]) return a[i] > b[i];
  }
  return true;
}
