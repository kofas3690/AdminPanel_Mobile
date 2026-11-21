import 'dart:convert';
import 'dart:typed_data';
import 'models.dart';

/// The server's Linux distribution: its short name and, when the panel has one, its logo (panel 6.20.0, contract section 19).
/// The logo is only ever drawn from a small SVG or PNG the panel sent over the pinned connection; anything odd means "no logo".
class DistroInfo {
  final String name;
  final String? svg;       // SVG text, or null
  final Uint8List? png;    // PNG bytes, or null
  const DistroInfo({this.name = '', this.svg, this.png});

  bool get hasLogo => svg != null || png != null;

  static const maxBytes = 200 * 1024;

  static DistroInfo? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['name'] is! String) return null;
    final name = (d['name'] as String).trim();
    if (name.length > 60) return null;
    String? svg;
    Uint8List? png;
    final logo = d['logo'];
    if (logo is Map && logo['type'] is String && logo['data'] is String) {
      final data = logo['data'] as String;
      if (data.length <= maxBytes * 4 ~/ 3 + 8) {
        try {
          final bytes = base64Decode(data);
          if (bytes.isNotEmpty && bytes.length <= maxBytes) {
            if (logo['type'] == 'image/svg+xml') {
              final t = utf8.decode(bytes);                     // throws on bytes that are not text
              // CSS in a <style> block is not drawn by the SVG renderer (every shape comes out black), so such a file is no logo.
              if (t.contains('<svg') && !RegExp(r'<style\b', caseSensitive: false).hasMatch(t)) svg = t;
            } else if (logo['type'] == 'image/png' && bytes.length > 8 && bytes[0] == 0x89 && bytes[1] == 0x50 && bytes[2] == 0x4E && bytes[3] == 0x47) {
              png = bytes;
            }
          }
        } on FormatException {
          // not base64 or not text: show no logo
        }
      }
    }
    return DistroInfo(name: name, svg: svg, png: png);
  }
}
