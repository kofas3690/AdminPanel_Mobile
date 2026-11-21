import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/ui.dart';

Widget host(AppColors c, Brightness b) => MaterialApp(
      theme: buildTheme(c, b),
      home: Scaffold(
        body: ListView(children: [
          const TabHeader(topBar: Text('server chip'), title: 'Backups', subtitle: 'atlas-web-01', actions: [Icon(Icons.tune_rounded)]),
          const PageHeading('Updates', subtitle: '12 packages'),
          const Panel(child: Text('panel')),
          const Pill('Running', Color(0xFF16A34A)),
          const IconBadge(Icons.dns_rounded, Color(0xFF2563EB)),
          const SectionTitle('Title'),
          const Ring(percent: 78, label: 'Memory', caption: '3 GB of 4 GB'),
          const Ring(percent: null, label: 'CPU'),
          const Dial(percent: 73, label: 'Memory', value: '2.9', unit: 'GB', caption: 'of 4 GB', icon: Icons.developer_board_rounded),
          const Dial(percent: 100, label: 'CPU', value: 'Very high', icon: Icons.memory_rounded),
          const Dial(percent: null, label: 'Disk', value: '-', icon: Icons.storage_rounded),
          const Notice('Something went wrong'),
          ActionTile(icon: Icons.dns_rounded, color: const Color(0xFF2563EB), title: 'Services', subtitle: 'Logs', onTap: () {}),
          Builder(builder: (context) => unitPill(context, 'failed', 'failed')),
        ]),
      ),
    );

void main() {
  for (final entry in {'light': [AppColors.light, Brightness.light], 'dark': [AppColors.dark, Brightness.dark]}.entries) {
    testWidgets('shared widgets build in the ${entry.key} theme', (tester) async {
      // a tall screen: the list builds its children lazily, so everything must fit to be found
      tester.view.physicalSize = const Size(800, 4000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(host(entry.value[0] as AppColors, entry.value[1] as Brightness));
      expect(find.text('panel'), findsOneWidget);
      expect(find.text('Backups'), findsOneWidget);
      expect(find.text('12 packages'), findsOneWidget);
      expect(find.text('server chip'), findsOneWidget);
      expect(find.text('78%'), findsOneWidget);
      expect(find.text('73'), findsOneWidget); // the dial's number
      expect(find.text('Very high'), findsOneWidget);
      expect(find.text('Failed'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  test('the two palettes differ and blend', () {
    expect(AppColors.light.bg, isNot(AppColors.dark.bg));
    final mid = AppColors.light.lerp(AppColors.dark, 0.5);
    expect(mid.bg, isNot(AppColors.light.bg));
    expect(AppColors.light.lerp(null, 0.5).bg, AppColors.light.bg);
  });

  test('ring colour warns at 75 and fails at 90', () {
    expect(Dial.colorsFor(40), Dial.cool);
    expect(Dial.colorsFor(75), Dial.warm);
    expect(Dial.busyWord(null), '-');
    expect(Dial.busyWord(10), 'Low');
    expect(Dial.busyWord(50), 'Normal');
    expect(Dial.busyWord(80), 'High');
    expect(Dial.busyWord(95), 'Very high');
    expect(Ring.colorFor(AppColors.light, 10), AppColors.light.brand);
    expect(Ring.colorFor(AppColors.light, 80), AppColors.light.warn);
    expect(Ring.colorFor(AppColors.light, 95), AppColors.light.bad);
  });
}
