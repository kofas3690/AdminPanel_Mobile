import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/md_lite.dart';

/// Formatted release notes (app 0.44.1): the same cases as the panel's tests/test_mdlite.py.
String spans(List<MdSpan> s) => s.map((x) => x.toString()).join();

void main() {
  test('a real release note', () {
    final b = mdParse('**Install**\n\n```bash\nsudo apt update\nsudo apt install ./adminpanel_6.60.1_all.deb\n```\n\n'
        '### New: release notes\nWith app **0.44.0**, the *Updates* screen shows them.\n- one `code` here\n- two\n  continued\n\n'
        '| It is | What to do |\n|---|---|\n| **Waiting** | Answer it in `pts/2` |\n| Paused | Type `fg` |\n\n1. first\n2. second\n\n> a quote\n\n---\n'
        'End [the guide](https://github.com/kofas3690/AdminPanel/blob/main/docs/INSTALL.md).');
    expect(b.map((x) => x.kind).toList(), ['p', 'pre', 'h', 'p', 'ul', 'table', 'ol', 'quote', 'hr', 'p']);
    expect(spans(b[0].spans), 'B<Install>');
    expect(b[1].code, 'sudo apt update\nsudo apt install ./adminpanel_6.60.1_all.deb');
    expect(b[2].level, 3);
    expect(spans(b[3].spans), '<With app >B<0.44.0><, the >I<Updates>< screen shows them.>');
    expect(b[4].items.map(spans).toList(), ['<one >C<code>< here>', '<two continued>']);
    expect(b[5].items.map(spans).toList(), ['<It is>', '<What to do>']);
    expect(b[5].rows.map((r) => r.map(spans).toList()).toList(), [
      ['B<Waiting>', '<Answer it in >C<pts/2>'],
      ['<Paused>', '<Type >C<fg>'],
    ]);
    expect(b[6].items.map(spans).toList(), ['<first>', '<second>']);
    expect(spans(b[7].inner.single.spans), '<a quote>');
    expect(spans(b[9].spans), '<End >L<the guide><.>');
  });

  test('HTML and odd links stay text', () {
    final b = mdParse('<script>alert(1)</script> [bad](javascript:alert(3)) [http](http://example.com) snake_case_name a * b');
    expect(b.single.kind, 'p');
    expect(spans(b.single.spans), '<<script>alert(1)</script> [bad](javascript:alert(3)) [http](http://example.com) snake_case_name a * b>');
  });

  test('headings, escapes, empty', () {
    final b = mdParse('# Heading 1\n###### Six\nplain\\*not italic\\*');
    expect(b.map((x) => '${x.kind}${x.level}').toList(), ['h1', 'h6', 'p0']);
    expect(spans(b[2].spans), '<plain*not italic*>');
    expect(mdParse(''), isEmpty);
  });

  test('a table under a list item is its own block', () {
    final b = mdParse('- **What to do:**\n\n  | It is | Do |\n  |---|---|\n  | Paused | `fg` |\n\n- **When:** later');
    expect(b.map((x) => x.kind).toList(), ['ul', 'table', 'ul']);
    expect(b[1].rows.single.map(spans).toList(), ['<Paused>', 'C<fg>']);
  });
}
