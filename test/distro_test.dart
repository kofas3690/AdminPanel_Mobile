import 'dart:convert';
import 'dart:io';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/distro.dart';
import 'package:adminpanel_mobile/distro_mark.dart';

/// Answers produced by the panel's own 6.20.0 route code (test/fixtures/README.md).
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];
Map<String, dynamic> env(Map<String, dynamic> data) => {'ok': true, 'data': data};
String b64(List<int> b) => base64Encode(b);
// A 1x1 transparent PNG.
final png1 = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==');

void main() {
  group('distro info', () {
    test('the answer from a real panel', () {
      final d = DistroInfo.tryParse(body('distro'))!;
      expect(d.name, 'Ubuntu');
      expect(d.hasLogo, isTrue);
      expect(d.svg, contains('<svg'));
      expect(d.png, isNull);
    });
    test('a server without a logo has a name only', () {
      final d = DistroInfo.tryParse(body('distro_none'))!;
      expect(d.name, startsWith('Debian'));
      expect(d.hasLogo, isFalse);
    });
    test('a png logo is accepted, a fake png is not', () {
      expect(DistroInfo.tryParse(env({'name': 'Mint', 'logo': {'type': 'image/png', 'data': b64(png1)}}))!.png, isNotNull);
      expect(DistroInfo.tryParse(env({'name': 'Mint', 'logo': {'type': 'image/png', 'data': b64(utf8.encode('not a png at all'))}}))!.hasLogo, isFalse);
    });
    test('anything odd means no logo, never an error', () {
      DistroInfo? p(Object? logo) => DistroInfo.tryParse(env({'name': 'X', 'logo': logo}));
      expect(p('x')!.hasLogo, isFalse);
      expect(p({'type': 'image/svg+xml', 'data': '!!! not base64 !!!'})!.hasLogo, isFalse);
      expect(p({'type': 'image/svg+xml', 'data': b64([0xff, 0xfe, 0xfd])})!.hasLogo, isFalse);            // not text
      expect(p({'type': 'image/svg+xml', 'data': b64(utf8.encode('<html></html>'))})!.hasLogo, isFalse);   // not an svg
      expect(p({'type': 'image/svg+xml', 'data': b64(utf8.encode('<svg><style>.a{fill:red}</style><rect class="a"/></svg>'))})!.hasLogo, isFalse);   // CSS classes draw black
      expect(p({'type': 'text/html', 'data': b64(utf8.encode('<svg/>'))})!.hasLogo, isFalse);
      expect(p({'type': 'image/svg+xml', 'data': b64(List.filled(DistroInfo.maxBytes + 1, 0x20))})!.hasLogo, isFalse);   // too big
      expect(p({'type': 'image/svg+xml', 'data': ''})!.hasLogo, isFalse);
      expect(p(null)!.hasLogo, isFalse);
    });
    test('an answer that is not an answer is null', () {
      expect(DistroInfo.tryParse(null), isNull);
      expect(DistroInfo.tryParse('hello'), isNull);
      expect(DistroInfo.tryParse(env({'logo': null})), isNull);
      expect(DistroInfo.tryParse(env({'name': 'x' * 100})), isNull);
    });
  });

  group('distro mark', () {
    Widget host(DistroInfo? i) => MaterialApp(home: Scaffold(body: Center(child: DistroMark(i, size: 20))));
    testWidgets('draws an svg logo', (t) async {
      await t.pumpWidget(host(DistroInfo.tryParse(body('distro'))));
      await t.pump();
      expect(find.byType(SvgPicture), findsOneWidget);
    });
    testWidgets('draws a png logo', (t) async {
      await t.pumpWidget(host(DistroInfo(name: 'Mint', png: png1)));
      expect(find.byType(Image), findsOneWidget);
    });
    testWidgets('draws nothing without a logo', (t) async {
      await t.pumpWidget(host(DistroInfo.tryParse(body('distro_none'))));
      expect(find.byType(SvgPicture), findsNothing);
      expect(find.byType(Image), findsNothing);
      await t.pumpWidget(host(null));
      expect(find.byType(SvgPicture), findsNothing);
    });
  });
}
