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

  /// The ntfy server is the one the ntfy app uses unless told otherwise.
  bool get defaultServer => RegExp(r'^https://ntfy\.sh/?$').hasMatch(server);

  /// How to subscribe by hand. The iPhone ntfy app does not open ntfy:// links (only the Android app does), so on an
  /// iPhone this is the way (0.38.2); on Android it is the fallback when the link does not open.
  List<String> get manualSteps => [
        'Open the ntfy app and tap + (top right).',
        'Long-press the topic box and choose Paste (the topic was copied).',
        defaultServer
            ? 'Leave "Use another server" off: this panel uses ntfy.sh.'
            : 'Switch on "Use another server" and enter $server (Copy server copies it).',
        if (hasToken) 'If the server asks you to sign in, use the access token saved on the panel.',
        'Tap Subscribe and allow notifications.',
        'Come back here and press "Send a test message".',
      ];

  /// Hides the middle of the topic for display (the full value is copied, not shown, unless asked).
  String get topicShort => topic.length <= 14 ? topic : '${topic.substring(0, 11)}...${topic.substring(topic.length - 3)}';
}
