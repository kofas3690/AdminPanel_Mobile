import 'models.dart';

/// Push alerts through the ntfy app (panel 6.12.0, contract section 18).

/// What the panel says about push. [topic] and [link] are secrets (anyone who knows the topic can read alerts): show them to
/// the administrator on request, never store them or write them to a log.
class PushInfo {
  final bool configured, enabled, hasToken;
  final String server, topic, link;
  const PushInfo({this.configured = false, this.enabled = false, this.hasToken = false, this.server = '', this.topic = '', this.link = ''});

  /// The link is only trusted when it really is an ntfy:// address, so a broken answer can never open some other app.
  static String _safeLink(Object? v) {
    if (v is! String || v.length > 300) return '';
    return RegExp(r'^ntfy://[A-Za-z0-9.\-]+(:\d{1,5})?/[A-Za-z0-9_\-]{1,64}(\?secure=false)?$').hasMatch(v) ? v : '';
  }

  static PushInfo? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['configured'] is! bool) return null;
    String s(Object? x) => x is String ? x : '';
    return PushInfo(
      configured: d['configured'] == true, enabled: d['enabled'] == true, hasToken: d['has_token'] == true,
      server: s(d['server']), topic: s(d['topic']), link: _safeLink(d['link']),
    );
  }

  /// Hides the middle of the topic for display (the full value is copied, not shown, unless asked).
  String get topicShort => topic.length <= 14 ? topic : '${topic.substring(0, 11)}...${topic.substring(topic.length - 3)}';
}
