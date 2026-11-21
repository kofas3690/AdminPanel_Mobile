import 'package:material_ui/material_ui.dart';
import 'safety.dart';
import 'ui.dart';

/// Safety settings of this phone (they apply to every server on it).
class SafetyPage extends StatefulWidget {
  final Safety safety;
  const SafetyPage({super.key, required this.safety});
  @override
  State<SafetyPage> createState() => _SafetyPageState();
}

class _SafetyPageState extends State<SafetyPage> {
  bool busy = false;
  String? problem;

  Future<void> _toggle(bool on) async {
    if (busy) return;
    setState(() { busy = true; problem = null; });
    String? msg;
    try {
      msg = await widget.safety.setRequireAuth(on);
    } catch (_) {
      msg = 'Could not change this setting.';
    }
    if (!mounted) return;
    setState(() { busy = false; problem = msg; });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Safety')),
        body: ListenableBuilder(
          listenable: widget.safety,
          builder: (context, _) => ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 28), children: [
            if (problem != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(problem!)),
            Panel(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 4, 8),
                // A plain row instead of SwitchListTile: the text gets all the room left of the switch, so it does not wrap early with large phone fonts.
                child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                  IconBadge(Icons.fingerprint_rounded, context.c.brand),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Ask for fingerprint or screen lock', style: TextStyle(color: context.c.ink, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text('Before service changes, installing updates, restarts, backups and unpairing. Uses the same lock as your phone.', style: TextStyle(color: context.c.muted)),
                  ])),
                  Switch(value: widget.safety.requireAuth, onChanged: busy ? null : _toggle),
                ]),
              ),
            ),
            const SectionTitle('What this does'),
            Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _line(context, 'Every change shows which server it is for and what will happen.'),
              _line(context, 'Installing updates asks you to type the server name.'),
              _line(context, 'If your rights on the panel changed while a screen was open, the action is refused and nothing is sent.'),
              _line(context, 'Turning the check on tests it first. If your phone has no screen lock, it stays off.'),
              _line(context, 'The panel still decides what each role may do; this only protects against someone holding your unlocked phone.'),
            ])),
          ]),
        ),
      );

  Widget _line(BuildContext context, String t) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.only(top: 6), child: Icon(Icons.circle, size: 6, color: context.c.muted)),
          const SizedBox(width: 10),
          Expanded(child: Text(t, style: TextStyle(color: context.c.ink, fontSize: 14, height: 1.3))),
        ]),
      );
}
