import 'package:material_ui/material_ui.dart';
import 'ui.dart';
import 'version.dart';
import 'tips.dart';

/// One row on the More screen.
class MoreItem {
  final IconData icon;
  final Color? color;
  final String title, subtitle;
  final VoidCallback onTap;
  final String? badge; // a small pill on the right ("secure", "2 waiting")
  const MoreItem(this.icon, this.title, this.subtitle, this.onTap, {this.color, this.badge});
}

class MoreSection {
  final String title;
  final List<MoreItem> items;
  const MoreSection(this.title, this.items);
}

/// The fifth tab: everything that is not a daily screen. Sections are built by the dashboard, which knows what this
/// phone and panel allow, so an item that would not work is simply not there.
class MorePage extends StatelessWidget {
  final String serverName;
  final List<MoreSection> sections;
  final ThemeMode mode;
  final Future<void> Function(ThemeMode) onMode;
  final VoidCallback onUnpair;
  const MorePage({super.key, required this.serverName, required this.sections, required this.mode, required this.onMode, required this.onUnpair});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return SafeArea(
      bottom: false,
      child: ListView(padding: EdgeInsets.fromLTRB(16, 12, 16, 24 + navRoom(context)), children: [
        Padding(padding: const EdgeInsets.fromLTRB(4, 0, 4, 0), child: Text('More', style: TextStyle(color: c.ink, fontSize: 28, fontWeight: FontWeight.w800))),
        Padding(padding: const EdgeInsets.fromLTRB(4, 0, 4, 4), child: Text('Settings for this phone and $serverName', style: TextStyle(color: c.muted, fontSize: 13.5))),
        const Padding(padding: EdgeInsets.only(top: 8), child: ScreenTip('more')),   // 0.72.0
        for (final s in sections) if (s.items.isNotEmpty) ...[
          SectionTitle(s.title.toUpperCase()),
          Panel(padding: const EdgeInsets.symmetric(vertical: 4), child: Column(children: [
            for (var i = 0; i < s.items.length; i++) ...[
              if (i > 0) const Divider(height: 1, indent: 64),
              ListTile(
                leading: IconBadge(s.items[i].icon, s.items[i].color ?? c.brand, size: 36),
                title: Text(s.items[i].title, style: TextStyle(color: c.ink, fontWeight: FontWeight.w700, fontSize: 15)),
                subtitle: Text(s.items[i].subtitle, style: TextStyle(color: c.muted, fontSize: 12.5)),
                trailing: s.items[i].badge != null ? Pill(s.items[i].badge!, c.ok) : Icon(Icons.chevron_right_rounded, color: c.muted),
                onTap: s.items[i].onTap,
              ),
            ],
          ])),
        ],
        const SectionTitle('APPEARANCE'),
        Panel(child: SizedBox(width: double.infinity, child: SegmentedButton<ThemeMode>(
          segments: const [
            ButtonSegment(value: ThemeMode.system, label: Text('Phone'), icon: Icon(Icons.brightness_auto_rounded)),
            ButtonSegment(value: ThemeMode.light, label: Text('Light'), icon: Icon(Icons.light_mode_rounded)),
            ButtonSegment(value: ThemeMode.dark, label: Text('Dark'), icon: Icon(Icons.dark_mode_rounded)),
          ],
          selected: {mode},
          onSelectionChanged: (s) => onMode(s.first),
        ))),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: onUnpair,
          style: OutlinedButton.styleFrom(foregroundColor: c.bad, side: BorderSide(color: c.bad.withAlpha(120))),
          icon: const Icon(Icons.link_off_rounded), label: const Text('Unpair this server'),
        ),
        Padding(padding: const EdgeInsets.only(top: 14), child: Center(child: Text('AdminPanel Mobile $appVersion', style: TextStyle(color: c.muted, fontSize: 12)))),
      ]),
    );
  }
}
