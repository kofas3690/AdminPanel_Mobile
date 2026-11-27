import 'package:material_ui/material_ui.dart';
import 'ui.dart';

/// A small, safe Markdown reader for release notes (app 0.44.1; the same rules as the panel's mdlite.js, 6.60.1).
/// [mdParse] turns the text into plain data; [MdLite] draws it with Text widgets only. Nothing is fetched or run:
/// no images, no HTML, and links are shown as text (their address is in the notes, which can be selected and copied).
/// It understands # headings, paragraphs, - * + lists, 1. lists, ``` code blocks, | tables |, > quotes, --- lines, and
/// inside a line `code`, **bold**, *italic* or _italic_, and [text](https://...). Anything else stays as text.

class MdSpan {
  final String text;
  final bool bold, italic, code, link;
  const MdSpan(this.text, {this.bold = false, this.italic = false, this.code = false, this.link = false});
  @override
  String toString() => '${bold ? 'B' : ''}${italic ? 'I' : ''}${code ? 'C' : ''}${link ? 'L' : ''}<$text>';
}

class MdBlock {
  /// h, p, pre, hr, quote, ul, ol, table
  final String kind;
  final int level;
  final List<MdSpan> spans;
  final String code;
  final List<List<MdSpan>> items; // list items, or a table's header cells
  final List<List<List<MdSpan>>> rows; // a table's rows
  final List<MdBlock> inner; // a quote's blocks
  const MdBlock(this.kind, {this.level = 0, this.spans = const [], this.code = '', this.items = const [], this.rows = const [], this.inner = const []});
}

List<MdSpan> mdInline(String s, {bool bold = false, bool italic = false}) {
  final out = <MdSpan>[];
  final buf = StringBuffer();
  void flush() {
    if (buf.isNotEmpty) {
      out.add(MdSpan(buf.toString(), bold: bold, italic: italic));
      buf.clear();
    }
  }

  final link = RegExp(r'^\[([^\]]{1,200})\]\((https://[^\s()]{1,300})\)');
  var i = 0;
  while (i < s.length) {
    final c = s[i];
    if (c == r'\' && i + 1 < s.length && r'\`*_[]()#|>-'.contains(s[i + 1])) {
      buf.write(s[i + 1]);
      i += 2;
      continue;
    }
    if (c == '`') {
      final j = s.indexOf('`', i + 1);
      if (j > i + 1) {
        flush();
        out.add(MdSpan(s.substring(i + 1, j), bold: bold, italic: italic, code: true));
        i = j + 1;
        continue;
      }
    }
    if (s.startsWith('**', i)) {
      final j = s.indexOf('**', i + 2);
      if (j > i + 2) {
        flush();
        out.addAll(mdInline(s.substring(i + 2, j), bold: true, italic: italic));
        i = j + 2;
        continue;
      }
    }
    if ((c == '*' || c == '_') && i + 1 < s.length && s[i + 1] != ' ' && s[i + 1] != c) {
      final j = s.indexOf(c, i + 1);
      final wordInside = c == '_' && i > 0 && RegExp(r'\w').hasMatch(s[i - 1]); // snake_case stays as it is
      if (j > i + 1 && s[j - 1] != ' ' && !wordInside) {
        flush();
        out.addAll(mdInline(s.substring(i + 1, j), bold: bold, italic: true));
        i = j + 1;
        continue;
      }
    }
    if (c == '[') {
      final m = link.firstMatch(s.substring(i));
      if (m != null) {
        flush();
        for (final x in mdInline(m.group(1)!, bold: bold, italic: italic)) {
          out.add(MdSpan(x.text, bold: x.bold, italic: x.italic, code: x.code, link: true));
        }
        i += m.group(0)!.length;
        continue;
      }
    }
    buf.write(c);
    i++;
  }
  flush();
  return out;
}

List<String> _cells(String line) {
  var l = line.trim();
  if (l.startsWith('|')) l = l.substring(1);
  if (l.endsWith('|') && !l.endsWith(r'\|')) l = l.substring(0, l.length - 1);
  final out = <String>[];
  final cur = StringBuffer();
  for (var i = 0; i < l.length; i++) {
    if (l[i] == r'\' && i + 1 < l.length && l[i + 1] == '|') {
      cur.write('|');
      i++;
      continue;
    }
    if (l[i] == '|') {
      out.add(cur.toString().trim());
      cur.clear();
      continue;
    }
    cur.write(l[i]);
  }
  out.add(cur.toString().trim());
  return out;
}

final _fence = RegExp(r'^\s*(```|~~~)\s*([\w+-]{0,20})\s*$');
final _heading = RegExp(r'^\s{0,3}(#{1,6})\s+(.*?)\s*#*\s*$');
final _rule = RegExp(r'^\s{0,3}([-*_])(\s*\1){2,}\s*$');
final _tableSep = RegExp(r'^\s*\|?\s*:?-{2,}:?\s*(\|\s*:?-{2,}:?\s*)*\|?\s*$');
final _quote = RegExp(r'^\s{0,3}>');
final _item = RegExp(r'^(\s*)([-*+]|\d{1,3}[.)])\s+(.*)$');
final _paraStop = RegExp(r'^\s{0,3}(#{1,6}\s|```|~~~|>)');

List<MdBlock> mdParse(String text) {
  final lines = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n');
  final blocks = <MdBlock>[];
  bool isSep(int k) => k < lines.length && _tableSep.hasMatch(lines[k]);
  var i = 0;
  while (i < lines.length && blocks.length < 400) {
    final l = lines[i];
    if (l.trim().isEmpty) {
      i++;
      continue;
    }
    var m = _fence.firstMatch(l);
    if (m != null) {
      final fence = m.group(1)!;
      final body = <String>[];
      i++;
      while (i < lines.length && !lines[i].trim().startsWith(fence)) {
        body.add(lines[i++]);
      }
      i++;
      blocks.add(MdBlock('pre', code: body.join('\n')));
      continue;
    }
    m = _heading.firstMatch(l);
    if (m != null) {
      blocks.add(MdBlock('h', level: m.group(1)!.length, spans: mdInline(m.group(2)!)));
      i++;
      continue;
    }
    if (_rule.hasMatch(l)) {
      blocks.add(const MdBlock('hr'));
      i++;
      continue;
    }
    if (l.contains('|') && isSep(i + 1)) {
      final head = _cells(l).map(mdInline).toList();
      final rows = <List<List<MdSpan>>>[];
      i += 2;
      while (i < lines.length && lines[i].contains('|') && lines[i].trim().isNotEmpty) {
        rows.add(_cells(lines[i++]).map(mdInline).toList());
      }
      blocks.add(MdBlock('table', items: head, rows: rows.take(100).toList()));
      continue;
    }
    if (_quote.hasMatch(l)) {
      final body = <String>[];
      while (i < lines.length && _quote.hasMatch(lines[i])) {
        body.add(lines[i++].replaceFirst(RegExp(r'^\s{0,3}>\s?'), ''));
      }
      blocks.add(MdBlock('quote', inner: mdParse(body.join('\n'))));
      continue;
    }
    m = _item.firstMatch(l);
    if (m != null) {
      final ordered = RegExp(r'\d').hasMatch(m.group(2)!);
      final items = <String>[];
      while (i < lines.length) {
        final x = _item.firstMatch(lines[i]);
        if (x != null) {
          items.add(x.group(3)!);
          i++;
          continue;
        }
        if (lines[i].contains('|') && isSep(i + 1)) break; // a table under an item: its own block
        if (lines[i].trim().isNotEmpty && RegExp(r'^\s{2,}\S').hasMatch(lines[i]) && items.isNotEmpty) {
          items[items.length - 1] += ' ${lines[i].trim()}';
          i++;
          continue;
        }
        break;
      }
      blocks.add(MdBlock(ordered ? 'ol' : 'ul', items: items.take(200).map(mdInline).toList()));
      continue;
    }
    final para = <String>[];
    while (i < lines.length &&
        lines[i].trim().isNotEmpty &&
        _item.firstMatch(lines[i]) == null &&
        !_paraStop.hasMatch(lines[i]) &&
        !(lines[i].contains('|') && isSep(i + 1))) {
      para.add(lines[i++].trim());
    }
    if (para.isEmpty) {
      para.add(l.trim());
      i++;
    }
    blocks.add(MdBlock('p', spans: mdInline(para.join(' '))));
  }
  return blocks;
}

/// Draws release notes from [text]. Each paragraph, item and code block can be selected and copied.
class MdLite extends StatelessWidget {
  final String text;
  final double fontSize;
  const MdLite(this.text, {super.key, this.fontSize = 12.5});

  @override
  Widget build(BuildContext context) => _blocks(context, mdParse(text));

  Widget _blocks(BuildContext context, List<MdBlock> blocks) {
    final c = context.c;
    final kids = <Widget>[];
    for (final b in blocks) {
      if (kids.isNotEmpty) kids.add(SizedBox(height: b.kind == 'h' ? 10 : 6));
      switch (b.kind) {
        case 'h':
          kids.add(_rich(context, b.spans, size: fontSize + (b.level <= 1 ? 3 : b.level == 2 ? 2 : 1), weight: FontWeight.w700));
        case 'p':
          kids.add(_rich(context, b.spans));
        case 'pre':
          kids.add(Container(
            width: double.infinity,
            padding: EdgeInsets.all(8),
            decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(8)),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SelectableText(b.code, style: TextStyle(fontFamily: 'monospace', fontSize: fontSize - 1, color: c.ink)),
            ),
          ));
        case 'hr':
          kids.add(Divider(height: 12));
        case 'quote':
          kids.add(Container(
            padding: EdgeInsets.only(left: 10),
            decoration: BoxDecoration(border: Border(left: BorderSide(color: c.muted, width: 3))),
            child: _blocks(context, b.inner),
          ));
        case 'ul':
        case 'ol':
          for (var n = 0; n < b.items.length; n++) {
            if (n > 0) kids.add(SizedBox(height: 3));
            kids.add(Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(
                width: b.kind == 'ol' ? 22 : 14,
                child: Text(b.kind == 'ol' ? '${n + 1}.' : '•', style: TextStyle(color: c.muted, fontSize: fontSize)),
              ),
              Expanded(child: _rich(context, b.items[n])),
            ]));
          }
        case 'table':
          final cols = [b.items.length, for (final r in b.rows) r.length].reduce((a, x) => a > x ? a : x);
          List<List<MdSpan>> pad(List<List<MdSpan>> r) => [...r, for (var k = r.length; k < cols; k++) const <MdSpan>[]];
          TableRow row(List<List<MdSpan>> r, {bool head = false}) => TableRow(children: [
                for (final cell in pad(r))
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: 220),
                      child: _rich(context, cell, weight: head ? FontWeight.w700 : null, selectable: false), // a table measures its cells
                    ),
                  ),
              ]);
          kids.add(SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Table(
              defaultColumnWidth: IntrinsicColumnWidth(),
              border: TableBorder.all(color: c.border),
              children: [row(b.items, head: true), for (final r in b.rows) row(r)],
            ),
          ));
      }
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: kids);
  }

  Widget _rich(BuildContext context, List<MdSpan> spans, {double? size, FontWeight? weight, bool selectable = true}) {
    final c = context.c;
    final fs = size ?? fontSize;
    final span = TextSpan(children: [
        for (final s in spans)
          TextSpan(
            text: s.text,
            style: TextStyle(
              color: s.link ? c.brand : c.ink,
              fontSize: s.code ? fs - 1 : fs,
              height: 1.35,
              fontFamily: s.code ? 'monospace' : null,
              backgroundColor: s.code ? c.bg : null,
              fontWeight: s.bold ? FontWeight.w700 : weight,
              fontStyle: s.italic ? FontStyle.italic : null,
              decoration: s.link ? TextDecoration.underline : null,
            ),
          ),
      ]);
    return selectable ? SelectableText.rich(span) : Text.rich(span);
  }
}
