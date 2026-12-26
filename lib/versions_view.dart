import 'package:material_ui/material_ui.dart';
import 'ui.dart';
import 'versions.dart';

/// A container's newer versions (panel 7.9.107; app 0.76.23): each with what kind it is and a Change to button, or, for a
/// container of a stack, where to change it instead.
class NewerVersionsCard extends StatelessWidget {
  final ContainerVersion v;
  final bool enabled;
  final String? busyTag; // the version being changed to, while its job runs
  final void Function(NewerVersion) onChange;
  const NewerVersionsCard({super.key, required this.v, required this.enabled, this.busyTag, required this.onChange});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('It runs ${v.tag}. Newer versions of ${v.repo} built for this server:', style: TextStyle(color: c.muted, fontSize: 12.5)),
      for (final n in v.newer) Padding(padding: const EdgeInsets.only(top: 10), child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(n.tag, style: TextStyle(color: c.ink, fontWeight: FontWeight.w800, fontSize: 15)),
          Text('${n.words}${n.updated.length >= 10 ? ', ${n.updated.substring(0, 10)}' : ''}',
              style: TextStyle(color: n.kind == 'major' ? c.warn : c.muted, fontSize: 12.5)),
        ])),
        if (v.stack.isEmpty) FilledButton.tonal(onPressed: enabled ? () => onChange(n) : null,
            child: busyTag == n.tag ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : Text('Change to ${n.tag}')),
      ])),
      Padding(padding: const EdgeInsets.only(top: 10), child: Text(v.stack.isNotEmpty
          ? 'It belongs to the stack ${v.stack}: change the version in the stack\'s file on the web panel (Stacks).'
          : 'Change version makes it again on that version with the same settings, watches it for a minute and puts the old one back if it does not stay up.',
          style: TextStyle(color: c.muted, fontSize: 12))),
    ]));
  }
}
