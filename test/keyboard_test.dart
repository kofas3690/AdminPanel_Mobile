import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/ui.dart';

/// The keyboard (0.37.1): it closes on a tap outside a text field and on Enter in the last field of a form; Enter in an
/// earlier field moves to the next one; tapping another text field keeps it open.
Widget form() => MaterialApp(
      theme: buildTheme(AppColors.light, Brightness.light),
      home: Scaffold(
        body: Column(children: [
          TextField(key: const Key('a'), onTapOutside: (_) => hideKeyboard(), textInputAction: TextInputAction.next),
          TextField(key: const Key('b'), onTapOutside: (_) => hideKeyboard(), textInputAction: TextInputAction.done),
          const SizedBox(key: Key('empty'), height: 300, width: 300),
          ElevatedButton(onPressed: () {}, child: const Text('Button')),
        ]),
      ),
    );

bool focused(WidgetTester t, String k) => t.widget<EditableText>(find.descendant(of: find.byKey(Key(k)), matching: find.byType(EditableText))).focusNode.hasFocus;

/// Every TextField in lib/, with its own arguments (up to the matching parenthesis).
List<(String, String)> fields() {
  final out = <(String, String)>[];
  for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
    final s = f.readAsStringSync();
    for (final m in RegExp(r'\bTextField\(').allMatches(s)) {
      var depth = 1, j = m.end;
      while (depth > 0 && j < s.length) {
        if (s[j] == '(') depth++;
        if (s[j] == ')') depth--;
        j++;
      }
      out.add((f.path, s.substring(m.end, j)));
    }
  }
  return out;
}

void main() {
  testWidgets('a tap outside closes the keyboard; another field keeps it', (t) async {
    await t.pumpWidget(form());
    await t.tap(find.byKey(const Key('a')));
    await t.pump();
    expect(focused(t, 'a'), isTrue);
    expect(t.testTextInput.isVisible, isTrue);
    await t.tap(find.byKey(const Key('b')));
    await t.pump();
    expect(focused(t, 'b'), isTrue, reason: 'moving to another field keeps typing there');
    await t.tapAt(t.getCenter(find.byKey(const Key('empty'))));
    await t.pump();
    expect(focused(t, 'b'), isFalse);
    expect(t.testTextInput.isVisible, isFalse);
    await t.tap(find.byKey(const Key('a')));
    await t.pump();
    await t.tap(find.text('Button'));
    await t.pump();
    expect(focused(t, 'a'), isFalse, reason: 'pressing a button also closes it');
  });

  testWidgets('Enter moves to the next field, then closes the keyboard', (t) async {
    await t.pumpWidget(form());
    await t.tap(find.byKey(const Key('a')));
    await t.pump();
    await t.testTextInput.receiveAction(TextInputAction.next);
    await t.pump();
    expect(focused(t, 'b'), isTrue);
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pump();
    expect(focused(t, 'a') || focused(t, 'b'), isFalse);
    expect(t.testTextInput.isVisible, isFalse);
  });

  test('every text field in the app closes the keyboard on a tap outside and says what Enter does', () {
    final all = fields();
    expect(all.length, greaterThanOrEqualTo(17));
    for (final (path, args) in all) {
      if (path.replaceAll('\\', '/').endsWith('lib/files_text_page.dart')) continue; // 0.76.26: the file editor, where Enter does add a line
      expect(args.contains('onTapOutside: (_) => hideKeyboard()'), isTrue, reason: '$path: a TextField without onTapOutside');
      expect(args.contains('textInputAction:'), isTrue, reason: '$path: a TextField without textInputAction');
      expect(args.contains('TextInputAction.newline') || args.contains('maxLines: null'), isFalse, reason: '$path: Enter must not add a line');
    }
  });
}
