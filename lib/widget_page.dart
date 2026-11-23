import 'package:material_ui/material_ui.dart';
import 'home_widget_sync.dart';
import 'models.dart';
import 'notify.dart' show isIOS;
import 'profiles.dart';
import 'servers.dart';
import 'ui.dart';

/// Switch for the home-screen widgets (Android, and iPhone since 0.32.0) and how to add them. They show status only: a server name, a score and counts.
class WidgetPage extends StatefulWidget {
  final ServerManager manager;
  const WidgetPage({super.key, required this.manager});
  @override
  State<WidgetPage> createState() => _WidgetPageState();
}

class _WidgetPageState extends State<WidgetPage> {
  bool on = false, loaded = false, busy = false;
  int? last;
  String? note;
  bool noGroup = false; // iPhone without an App Group: the switch would do nothing
  String? groupNote; // iPhone only: what the signing gave this install

  @override
  void initState() {
    super.initState();
    _read();
  }

  Future<void> _read() async {
    final e = await widgetEnabled();
    final l = await widgetLastPush();
    final gn = await widgetGroupNote();
    final ng = await widgetNoGroup();
    if (mounted) setState(() { on = e; last = l; loaded = true; groupNote = gn; noGroup = ng; });
  }

  List<ServerProfile> get _servers => List.of(widget.manager.servers);

  Future<void> _set(bool v) async {
    if (busy) return;
    setState(() { busy = true; note = null; });
    await setWidgetEnabled(v, _servers, activeId: widget.manager.active?.id);
    await _read();
    if (mounted) setState(() { busy = false; note = v ? 'Done. Add the widget from the home screen if you have not yet.' : 'Switched off. The widgets show "Open AdminPanel".'; });
  }

  Future<void> _now() async {
    if (busy) return;
    setState(() { busy = true; note = null; });
    await syncWidgets(_servers, activeId: widget.manager.active?.id, force: true);
    await _read();
    if (mounted) setState(() { busy = false; note = 'Updated.'; });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Scaffold(
      appBar: plainBar(),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 28), children: [
        const PageHeading('Home-screen widget', subtitle: 'Status at a glance, without opening the app.'),
        if (note != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(note!, color: c.brand)),
        if (groupNote != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(groupNote!, color: c.muted)),
        Panel(padding: const EdgeInsets.symmetric(vertical: 4), child: Column(children: [
          SwitchListTile(
            value: on, onChanged: !loaded || busy || noGroup ? null : _set,
            title: const Text('Show server status on the home screen'),
            subtitle: Text(last == null ? 'Not updated yet' : 'Last updated ${formatAge(DateTime.now().millisecondsSinceEpoch ~/ 1000 - last!)}'),
          ),
          if (on) ListTile(
            leading: const Icon(Icons.refresh_rounded), title: const Text('Update now'), enabled: !busy, onTap: _now,
          ),
        ])),
        const SectionTitle('What it shows'),
        Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Health widget: the name and health score of the server you opened last, as a gradient dial.', style: TextStyle(color: c.ink, fontSize: 14)),
          const SizedBox(height: 6),
          Text('Resources widget: CPU, memory and disk of that server as three dials, with the amount used.', style: TextStyle(color: c.ink, fontSize: 14)),
          const SizedBox(height: 8),
          Text('Fleet widget: how many servers are healthy, warning or offline, and the number of active alerts.', style: TextStyle(color: c.ink, fontSize: 14)),
          const SizedBox(height: 8),
          Text('Only a name, a score and counts are saved for the widgets. Never the address, the sign-in, alert text or service names. Tapping a widget opens the app. Switching this off wipes what was saved.', style: TextStyle(color: c.muted, fontSize: 13)),
        ])),
        const SectionTitle('Add it'),
        Panel(child: Text(isIOS ? 'Press and hold an empty spot on the home screen, tap the + at the top, search for AdminPanel and add a widget. An iPhone only gets new numbers when you open the app, so a widget can show old values: it says how long ago it was updated. Open the app and tap Update now to refresh it.' : 'Press and hold an empty spot on the home screen, choose Widgets, find AdminPanel and drag a widget out. Android decides when the widget redraws; the app refreshes the numbers about every 15 to 30 minutes in the background, and whenever you open it.', style: TextStyle(color: c.muted, fontSize: 13.5))),
      ]),
    );
  }
}
